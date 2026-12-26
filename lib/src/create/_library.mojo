"""Shared libraries by platform-neutral name.

A leaf module: it imports nothing from `create` and nothing re-exports it.
Every FFI binding (`image`, `text`, `render`, `audio`, `_platform`) opens its
library through `load_library`, so the platform's file naming and search
rules are decided in one place.

A library is named by its stem and the version in its soname, `libpng16`
and 16, and the platform spells the file: `libpng16.so.16` on Linux,
`libpng16.16.dylib` on macOS. That is the name a program linked against the
library would ask for, so it pins the ABI the bindings were written for, and
it is what the runtime package installs. The unversioned `libpng16.so` is a
development symlink, missing from a system without the `-devel` packages.

Where the library is found differs by platform. On Linux an executable's
run path covers `dlopen` as well: `mojo`'s (`$ORIGIN/../lib`) and a `mojo
build` binary's (the environment's `lib`, absolute) both find the pixi
environment's copy from a bare name. macOS applies an executable's
`LC_RPATH` only to `@rpath/` names, so a bare name searches just the default
fallback directories and misses the environment. So:

1. The environment's `lib` directory, from `CONDA_PREFIX` (set by `pixi run`
   and `pixi shell`), on every platform.
2. On macOS, `@rpath/` and the name: a built binary run outside the
   environment, through the run path `mojo build` gave it.
3. The bare name, left to the platform's own search.

A library is opened once per process and kept in a process-wide table, so a
binding that asks for it on every call, as FreeType's does for every glyph,
pays for the search only the first time.
"""

from std.collections import Dict
from std.ffi import RTLD, _DLHandle, _Global
from std.os import abort, getenv
from std.os.path import exists
from std.sys.info import CompilationTarget


def _new_libraries() -> Dict[String, _DLHandle]:
    return Dict[String, _DLHandle]()


comptime _LIBRARIES = _Global["create_shared_libraries", _new_libraries]
"""Every library opened so far, by file name."""


def load_library(stem: String, version: Int) raises -> _DLHandle:
    """Open the shared library `stem` at soname `version` (`libSDL3` 0,
    `libfreetype` 6, ...).

    Opened on the first call and kept, so a later call returns the same
    library from a table. A library that fails to open isn't kept, and the
    next call tries again.
    """
    var name: String
    comptime if CompilationTarget.is_macos():
        name = String(stem, ".", version, ".dylib")
    else:
        name = String(stem, ".so.", version)
    var libraries: Pointer[Dict[String, _DLHandle], MutUntrackedOrigin]
    try:
        libraries = _LIBRARIES.get_or_create_ptr()
    except e:
        abort(
            String(
                "create: cannot allocate the shared libraries' table (", e, ")"
            )
        )
    var kept = libraries[].get(name)
    if kept:
        return kept.value()
    var library = _open(name)
    libraries[][name] = library
    return library


def open_library(path: String) raises -> _DLHandle:
    """Open the shared library at `path`, a build of a program, with its names
    kept to itself: two builds export the same names, and neither may be given
    the other's."""
    return _DLHandle(path, RTLD.NOW | RTLD.LOCAL)


def _open(name: String) raises -> _DLHandle:
    """`name` opened from the first place it is found."""
    var prefix = getenv("CONDA_PREFIX")
    if prefix:
        var path = prefix + "/lib/" + name
        if exists(path):
            return _DLHandle(path)
    comptime if CompilationTarget.is_macos():
        try:
            return _DLHandle("@rpath/" + name)
        except:
            pass
    return _DLHandle(name)
