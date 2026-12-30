"""A pool of threads that runs one job over many tiles at once.

The CPU replay draws a frame as windows of rows, and the windows don't touch
each other's pixels, so several threads can draw them at the same time. The
threads are POSIX threads, started through `external_call`: libc is linked
into every program, and the Mojo runtime works on a thread it didn't start.

A pool's workers are started once and kept. Between jobs each waits on a
condition variable; `run` wakes them all, and every thread, the caller's
included, takes tiles from a shared counter until none are left. So a fast
thread takes more tiles than a slow one, and a tile that costs more holds up
only the thread drawing it.

A job is a plain Mojo function, given to `run` as a parameter. It can't
raise through C, so a C-ABI trampoline calls it, catches what it raises, and
keeps the first error, which `run` raises once every tile is done.
"""

from std.atomic import Atomic
from std.bit import pop_count
from std.ffi import _Global, external_call
from std.math import max, min
from std.memory import OwnedPointer
from std.os import getenv
from std.os.path import exists
from std.sys.info import CompilationTarget

from create._bytes import cstr

comptime _Trampoline = def(Int, Int, Int) thin abi("C") -> None
"""A job as the pool calls it: its shared state's address, a tile, and the
calling thread's index."""

comptime _Entry = def(Int) thin abi("C") -> Int
"""`pthread_create`'s start routine, `void *(*)(void *)`."""

comptime _SYNC_BYTES = 128
"""Room for a `pthread_mutex_t`, `pthread_cond_t`, or `pthread_attr_t` on
Linux and macOS, which need at most 64."""

comptime _STACK_BYTES = 8 * 1024 * 1024
"""Each thread's stack: Linux's default for a thread, rather than macOS's
512 KB, so a job runs the same on both."""

comptime MAX_THREADS = 16
"""The most threads the pool uses unless `CREATE_THREADS` asks for more:
past it, drawing a frame is limited by the memory's speed, not the cores'."""

comptime _MOST_THREADS = 256
"""The most threads `CREATE_THREADS` can ask for."""


def _nothing(shared: Int, tile: Int, thread: Int) abi("C"):
    pass


struct _Shared(Movable):
    """What the caller and every worker read: on the heap, at an address
    that doesn't move."""

    var mutex: List[UInt8]
    var wake: List[UInt8]
    """Signalled when a job starts or the pool stops."""
    var done: List[UInt8]
    """Signalled when the last worker finishes a job."""
    var generation: Int
    """Counts the jobs started; under `mutex`."""
    var running: Int
    """Workers still in the current job; under `mutex`."""
    var stop: Bool
    """Set when the pool is dropped; under `mutex`."""
    var started: Atomic[Int64]
    """Workers started, which gives each its index."""
    var next: Atomic[Int64]
    """The next tile to take."""
    var failed: Atomic[Int64]
    """Tiles that raised in the current job."""
    var error: String
    """The first raised tile's error, written by the tile that set
    `failed` from 0."""
    var tiles: Int
    var trampoline: _Trampoline
    var context: Int

    def __init__(out self):
        self.mutex = List[UInt8](length=_SYNC_BYTES, fill=0)
        self.wake = List[UInt8](length=_SYNC_BYTES, fill=0)
        self.done = List[UInt8](length=_SYNC_BYTES, fill=0)
        self.generation = 0
        self.running = 0
        self.stop = False
        self.started = Atomic[Int64](0)
        self.next = Atomic[Int64](0)
        self.failed = Atomic[Int64](0)
        self.error = String()
        self.tiles = 0
        self.trampoline = _nothing
        self.context = 0


comptime _SharedPointer = Pointer[_Shared, MutUntrackedOrigin]


def _lock(p: List[UInt8]):
    _ = external_call["pthread_mutex_lock", Int32](p.unsafe_ptr())


def _unlock(p: List[UInt8]):
    _ = external_call["pthread_mutex_unlock", Int32](p.unsafe_ptr())


def _start_thread(entry: _Entry, argument: Int) -> Optional[UInt64]:
    """Start a thread that runs `entry(argument)`, and return its
    `pthread_t`, to be joined: `None` when the system doesn't let it."""
    var attributes = List[UInt8](length=_SYNC_BYTES, fill=0)
    _ = external_call["pthread_attr_init", Int32](attributes.unsafe_ptr())
    _ = external_call["pthread_attr_setstacksize", Int32](
        attributes.unsafe_ptr(), _STACK_BYTES
    )
    var thread: UInt64 = 0
    var failed = external_call["pthread_create", Int32](
        Pointer(to=thread), attributes.unsafe_ptr(), entry, argument
    )
    _ = external_call["pthread_attr_destroy", Int32](attributes.unsafe_ptr())
    if failed != 0:
        return None
    return thread


def _pull(shared: _SharedPointer, thread: Int):
    """Run tiles taken from the counter until none are left."""
    var trampoline = shared[].trampoline
    var tiles = shared[].tiles
    while True:
        var tile = Int(shared[].next.fetch_add(1))
        if tile >= tiles:
            return
        trampoline(Int(shared), tile, thread)


def _tile[
    job: def(Int, Int, Int) raises thin
](address: Int, tile: Int, thread: Int) abi("C"):
    """Run `job` on `tile`, keeping what it raises for `run`."""
    var shared = _SharedPointer(unsafe_from_address=address)
    try:
        job(shared[].context, tile, thread)
    except e:
        if shared[].failed.fetch_add(1) == 0:
            shared[].error = String(e)


def _worker(address: Int) abi("C") -> Int:
    """A worker's life: wait for a job, take its tiles, say it is done, and
    again, until the pool stops."""
    var shared = _SharedPointer(unsafe_from_address=address)
    var thread = Int(shared[].started.fetch_add(1)) + 1
    var seen = 0
    while True:
        _lock(shared[].mutex)
        while shared[].generation == seen and not shared[].stop:
            _ = external_call["pthread_cond_wait", Int32](
                shared[].wake.unsafe_ptr(), shared[].mutex.unsafe_ptr()
            )
        if shared[].stop:
            _unlock(shared[].mutex)
            return 0
        seen = shared[].generation
        _unlock(shared[].mutex)
        _pull(shared, thread)
        _lock(shared[].mutex)
        shared[].running -= 1
        if shared[].running == 0:
            _ = external_call["pthread_cond_signal", Int32](
                shared[].done.unsafe_ptr()
            )
        _unlock(shared[].mutex)


struct _Pool(Movable):
    """Threads that run a job's tiles with the caller: `threads() - 1`
    workers, and the thread that calls `run`. One job at a time, from one
    thread: `run` isn't reentrant, so a pool shared between threads is
    claimed first (`claim_shared_pool`)."""

    var _owner: OwnedPointer[_Shared]
    var _shared: _SharedPointer
    var _workers: List[UInt64]
    """Each worker's `pthread_t`."""

    def __init__(out self, threads: Int):
        """A pool of up to `threads` threads, the caller's included: it
        starts `threads - 1` workers, or as many as the system lets it
        before `pthread_create` fails. So a process that can't start
        threads, such as one at its thread limit or in a sandbox, gets a
        pool of the caller alone, which draws as well, only slower.
        `threads()` says how many it got."""
        self._owner = OwnedPointer(_Shared())
        self._shared = _SharedPointer(
            unsafe_from_address=Int(Pointer(to=self._owner[]))
        )
        self._workers = List[UInt64]()
        _ = external_call["pthread_mutex_init", Int32](
            self._shared[].mutex.unsafe_ptr(), Int(0)
        )
        _ = external_call["pthread_cond_init", Int32](
            self._shared[].wake.unsafe_ptr(), Int(0)
        )
        _ = external_call["pthread_cond_init", Int32](
            self._shared[].done.unsafe_ptr(), Int(0)
        )
        for _ in range(max(threads, 1) - 1):
            guard case .some(thread) = _start_thread(
                _worker, Int(self._shared)
            ) else:
                break
            self._workers.append(thread)

    def threads(self) -> Int:
        """The threads that run a job's tiles, the caller's included; a
        tile's `thread` index is less than it."""
        return len(self._workers) + 1

    def run[
        job: def(Int, Int, Int) raises thin
    ](mut self, context: Int, tiles: Int) raises:
        """Call `job(context, tile, thread)` once for every `tile` from 0 to
        `tiles - 1`, on the workers and the calling thread, and return when
        every one has returned. `thread` names the thread running the tile,
        0 for the caller, so a job can give each its own memory.

        Tiles run in no set order, and at the same time as each other.
        Every tile runs even when one raises; then the first error raised
        is raised here."""
        if tiles <= 0:
            return
        ref shared = self._shared[]
        shared.trampoline = _tile[job]
        shared.context = context
        shared.tiles = tiles
        shared.next.store(0)
        shared.failed.store(0)
        shared.error = String()
        if len(self._workers) == 0 or tiles == 1:
            _pull(self._shared, 0)
        else:
            _lock(shared.mutex)
            shared.running = len(self._workers)
            shared.generation += 1
            _ = external_call["pthread_cond_broadcast", Int32](
                shared.wake.unsafe_ptr()
            )
            _unlock(shared.mutex)
            _pull(self._shared, 0)
            _lock(shared.mutex)
            while shared.running > 0:
                _ = external_call["pthread_cond_wait", Int32](
                    shared.done.unsafe_ptr(), shared.mutex.unsafe_ptr()
                )
            _unlock(shared.mutex)
        if shared.failed.load() > 0:
            raise Error(shared.error)

    def __deinit__(deinit self):
        """Stop the workers and wait for each to end."""
        _lock(self._shared[].mutex)
        self._shared[].stop = True
        _ = external_call["pthread_cond_broadcast", Int32](
            self._shared[].wake.unsafe_ptr()
        )
        _unlock(self._shared[].mutex)
        for i in range(len(self._workers)):
            _ = external_call["pthread_join", Int32](self._workers[i], Int(0))
        _ = external_call["pthread_mutex_destroy", Int32](
            self._shared[].mutex.unsafe_ptr()
        )
        _ = external_call["pthread_cond_destroy", Int32](
            self._shared[].wake.unsafe_ptr()
        )
        _ = external_call["pthread_cond_destroy", Int32](
            self._shared[].done.unsafe_ptr()
        )
        # The shared state must outlive every use above: dropped any
        # earlier, a worker would wait on freed memory.
        _ = self._owner^


def _cpu_list_count(text: String) -> Int:
    """How many CPUs a Linux CPU list names, such as `0-7,16-23` (16): 0
    when it isn't one."""
    var count = 0
    for part in text.strip().split(","):
        var bounds = part.split("-")
        try:
            if len(bounds) == 1:
                _ = Int(bounds[0])
                count += 1
            elif len(bounds) == 2:
                count += Int(bounds[1]) - Int(bounds[0]) + 1
            else:
                return 0
        except:
            return 0
    return count


def _affinity_count() -> Int:
    """The CPUs the process may run on (`sched_getaffinity`), each hardware
    thread counted: 0 when the system doesn't say.

    The mask starts as glibc's `cpu_set_t`, 1024 CPUs, and doubles while
    the call fails, since a kernel built for more CPUs refuses a mask too
    small for them all.
    """
    var size = 128
    while size <= 65536:
        var mask = List[UInt8](length=size, fill=0)
        var failed = external_call["sched_getaffinity", Int32](
            Int32(0), size, mask.unsafe_ptr()
        )
        if failed == 0:
            var count = 0
            for byte in mask:
                count += Int(pop_count(byte))
            return count
        size *= 2
    return 0


def _quota_cpus(text: String) -> Int:
    """The CPUs a cgroup's `cpu.max`, such as `150000 100000`, allows,
    rounded up (2): 0 when it sets no quota (`max 100000`) or isn't one."""
    var fields = text.split()
    if len(fields) != 2:
        return 0
    try:
        var quota = Int(fields[0])
        var period = Int(fields[1])
        if quota <= 0 or period <= 0:
            return 0
        return (quota + period - 1) // period
    except:
        return 0


def _read(path: String) -> String:
    """The file at `path`, or nothing when it can't be read."""
    if not exists(path):
        return String()
    try:
        with open(path, "r") as f:
            return f.read()
    except:
        return String()


def _cgroup_cpus() -> Int:
    """The CPUs the process's cgroup and its parents allow, the least of
    their quotas (cgroup v2): 0 when none sets one, as outside a container
    or a CI runner."""
    var group = String()
    for line in _read("/proc/self/cgroup").splitlines():
        if line.startswith("0::"):
            group = String(line[byte=3:].strip())
    var folder = String("/sys/fs/cgroup")
    var least = _quota_cpus(_read(folder + "/cpu.max"))
    for part in group.split("/"):
        if not part:
            continue
        folder += "/" + part
        var cpus = _quota_cpus(_read(folder + "/cpu.max"))
        if cpus > 0 and (least == 0 or cpus < least):
            least = cpus
    return least


def _cores() -> Int:
    """The hardware threads a replay should use: the performance cores',
    where a processor has two kinds, otherwise every one online. On Linux,
    no more than the process may run on (`taskset`) and its cgroup's quota
    allows (a container's CPU limit)."""
    comptime if CompilationTarget.is_macos():
        var count: Int64 = 0
        var size = 8
        var name = cstr("hw.perflevel0.logicalcpu")
        var found = external_call["sysctlbyname", Int32](
            name.unsafe_ptr(),
            Pointer(to=count),
            Pointer(to=size),
            Int(0),
            Int(0),
        )
        if found == 0 and count > 0:
            return Int(count)
        # `_SC_NPROCESSORS_ONLN` on macOS.
        return max(Int(external_call["sysconf", Int](Int32(58))), 1)
    else:
        var count = _affinity_count()
        if count <= 0:
            # `_SC_NPROCESSORS_ONLN` on Linux.
            count = Int(external_call["sysconf", Int](Int32(84)))
        # An Intel processor with performance and efficiency cores lists
        # its performance cores here.
        var performance = _cpu_list_count(_read("/sys/devices/cpu_core/cpus"))
        if performance > 0:
            count = min(count, performance)
        var quota = _cgroup_cpus()
        if quota > 0:
            count = min(count, quota)
        return max(count, 1)


def thread_count() -> Int:
    """The threads a replay draws on: `CREATE_THREADS` when it is a whole
    number of 1 or more (1 draws on the calling thread alone), otherwise
    the cores `_cores` counts, at most `MAX_THREADS`.

    The variable belongs to the environment the program runs in, not to the
    program, so a value that isn't a thread count is ignored rather than
    stopping the program."""
    var asked = getenv("CREATE_THREADS")
    if asked:
        try:
            var n = Int(asked.strip())
            if n >= 1:
                return min(n, _MOST_THREADS)
        except:
            pass
    return min(_cores(), MAX_THREADS)


struct _PoolSlot(Movable):
    """The process's pool, made when it is first asked for, and whether a
    replay holds it."""

    var pool: Optional[_Pool]
    var claimed: Atomic[Int64]

    def __init__(out self):
        self.pool = None
        self.claimed = Atomic[Int64](0)


def _new_pool_slot() -> _PoolSlot:
    return _PoolSlot()


comptime _POOL = _Global["create_replay_pool", _new_pool_slot]


def claim_shared_pool() raises -> Bool:
    """Claim the process's pool for one replay: `False` when a replay on
    another thread holds it, such as one of two offscreen canvases drawn at
    once, and the caller draws on its own thread instead. A claim is
    released with `release_shared_pool`."""
    var free: Int64 = 0
    return _POOL.get_or_create_ptr()[].claimed.compare_exchange(free, 1)


def release_shared_pool() raises:
    """Release the claim `claim_shared_pool` made."""
    _POOL.get_or_create_ptr()[].claimed.store(0)


def shared_pool() raises -> ref[MutUntrackedOrigin] _Pool:
    """The process's pool, `thread_count()` threads or as many as start,
    started on the first call and kept for the rest of the run. Call it
    only while holding the claim (`claim_shared_pool`)."""
    ref slot = _POOL.get_or_create_ptr()[]
    if not slot.pool:
        slot.pool = _Pool(thread_count())
    return slot.pool.value()
