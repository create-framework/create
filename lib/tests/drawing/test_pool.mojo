"""The worker pool the CPU replay draws its tiles on."""

from std.atomic import Atomic
from std.memory import ArcPointer
from std.os import getenv, setenv, unsetenv
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create.drawing._pool import (
    MAX_THREADS,
    _Pool,
    _cpu_list_count,
    _quota_cpus,
    claim_shared_pool,
    release_shared_pool,
    thread_count,
)


struct _Counts(Movable):
    """How often each tile ran, and on which thread, written by the tiles."""

    var runs: List[Atomic[Int64]]
    var threads: List[Int]

    def __init__(out self, tiles: Int):
        self.runs = List[Atomic[Int64]](capacity=tiles)
        for _ in range(tiles):
            self.runs.append(Atomic[Int64](0))
        self.threads = List[Int](length=tiles, fill=-1)


def _count(context: Int, tile: Int, thread: Int) raises:
    ref counts = Pointer[_Counts, MutUntrackedOrigin](
        unsafe_from_address=context
    )[]
    _ = counts.runs[tile].fetch_add(1)
    counts.threads[tile] = thread


def test_every_tile_runs_once() raises -> None:
    for threads in [1, 2, 8]:
        var pool = _Pool(threads)
        assert_equal(pool.threads(), threads)
        for tiles in [1, 3, 8, 100]:
            var counts = _Counts(tiles)
            pool.run[_count](Int(Pointer(to=counts)), tiles)
            for tile in range(tiles):
                assert_equal(
                    Int(counts.runs[tile].load()),
                    1,
                    String(threads, " threads, tile ", tile, " of ", tiles),
                )
                assert_true(
                    counts.threads[tile] >= 0
                    and counts.threads[tile] < threads,
                    "a thread index out of range",
                )


def test_no_tiles_runs_nothing() raises -> None:
    var pool = _Pool(4)
    var counts = _Counts(1)
    pool.run[_count](Int(Pointer(to=counts)), 0)
    assert_equal(Int(counts.runs[0].load()), 0)


def _busy(tile: Int) raises -> Int:
    """Heap, strings, dictionaries, shared pointers, and raising, as a
    replay's tile uses them, on whichever thread runs it."""
    var numbers = List[Int]()
    for i in range(500):
        numbers.append(i * tile)
    var total = 0
    for n in numbers:
        total += n
    var text = String("tile ")
    for i in range(20):
        text += String(i)
    var names = Dict[Int, String]()
    for i in range(50):
        names[i] = String(i * tile)
    var shared = ArcPointer(numbers.copy())
    var shares = List[ArcPointer[List[Int]]]()
    for _ in range(10):
        shares.append(shared)
    total += text.byte_length() + len(names) + len(shares[3][])
    try:
        if tile % 3 == 0:
            raise Error("caught")
    except e:
        if String(e) == "caught":
            total += 1
    return total


def _expected(tile: Int) -> Int:
    var total = 0
    for i in range(500):
        total += i * tile
    var text = String("tile ")
    for i in range(20):
        text += String(i)
    total += text.byte_length() + 50 + 500
    if tile % 3 == 0:
        total += 1
    return total


struct _Results(Movable):
    var values: List[Int]

    def __init__(out self, tiles: Int):
        self.values = List[Int](length=tiles, fill=0)


def _work(context: Int, tile: Int, thread: Int) raises:
    ref results = Pointer[_Results, MutUntrackedOrigin](
        unsafe_from_address=context
    )[]
    results.values[tile] = _busy(tile)


def test_the_mojo_runtime_works_on_the_workers() raises -> None:
    var pool = _Pool(8)
    var tiles = 256
    var results = _Results(tiles)
    pool.run[_work](Int(Pointer(to=results)), tiles)
    for tile in range(tiles):
        assert_equal(results.values[tile], _expected(tile))


def _raise_on_odd(context: Int, tile: Int, thread: Int) raises:
    _count(context, tile, thread)
    if tile % 2 == 1:
        raise Error("tile ", tile, " failed")


def test_a_raising_tile_raises_from_run_after_every_tile() raises -> None:
    for threads in [1, 4]:
        var pool = _Pool(threads)
        var counts = _Counts(20)
        with assert_raises(contains="failed"):
            pool.run[_raise_on_odd](Int(Pointer(to=counts)), 20)
        for tile in range(20):
            assert_equal(Int(counts.runs[tile].load()), 1, "every tile ran")
        # The error is the job's, not kept for the next one.
        var again = _Counts(4)
        pool.run[_count](Int(Pointer(to=again)), 4)
        # Passed only by address, so kept alive past the call by hand.
        _ = again^


def test_many_jobs_in_a_row() raises -> None:
    var pool = _Pool(4)
    for job in range(2000):
        var tiles = 1 + job % 9
        var counts = _Counts(tiles)
        pool.run[_count](Int(Pointer(to=counts)), tiles)
        for tile in range(tiles):
            assert_equal(Int(counts.runs[tile].load()), 1)


def test_pools_start_and_stop() raises -> None:
    # Dropping a pool joins its workers, so starting and dropping many
    # leaves no thread behind to run out of.
    for _ in range(200):
        var pool = _Pool(4)
        var counts = _Counts(4)
        pool.run[_count](Int(Pointer(to=counts)), 4)
        _ = pool^
        _ = counts^


def test_thread_count_reads_create_threads() raises -> None:
    # The test runner may set the variable itself; put it back after.
    var outside = getenv("CREATE_THREADS")
    _ = unsetenv("CREATE_THREADS")
    var cores = thread_count()
    assert_true(cores >= 1 and cores <= MAX_THREADS)
    _ = setenv("CREATE_THREADS", "3")
    assert_equal(thread_count(), 3)
    _ = setenv("CREATE_THREADS", " 1 ")
    assert_equal(thread_count(), 1)
    _ = setenv("CREATE_THREADS", "40")
    assert_equal(thread_count(), 40, "asked for, so above the cap")
    for wrong in ["0", "-2", "two", "", "1.5"]:
        _ = setenv("CREATE_THREADS", wrong)
        assert_equal(thread_count(), cores, String("CREATE_THREADS=", wrong))
    _ = unsetenv("CREATE_THREADS")
    assert_equal(thread_count(), cores)
    if outside:
        _ = setenv("CREATE_THREADS", outside)


def test_the_shared_pool_has_one_claim_at_a_time() raises -> None:
    assert_true(claim_shared_pool())
    assert_false(claim_shared_pool(), "held, so another replay draws alone")
    release_shared_pool()
    assert_true(claim_shared_pool())
    release_shared_pool()


def test_cpu_lists_and_quotas_count_cpus() raises -> None:
    assert_equal(_cpu_list_count("0-7,16-23\n"), 16)
    assert_equal(_cpu_list_count("3"), 1)
    assert_equal(_cpu_list_count(""), 0)
    assert_equal(_quota_cpus("200000 100000\n"), 2)
    assert_equal(_quota_cpus("150000 100000"), 2, "rounded up")
    assert_equal(_quota_cpus("50000 100000"), 1)
    assert_equal(_quota_cpus("max 100000"), 0, "no quota")
    assert_equal(_quota_cpus(""), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
