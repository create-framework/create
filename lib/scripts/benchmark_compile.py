"""Measures how long a Create program takes to compile.

    pixi run benchmark-compile                       -> every program below
    pixi run benchmark-compile use_ui hello          -> those programs, by name
    pixi run benchmark-compile path/to/program.mojo  -> any program, by path
    pixi run benchmark-compile --runs 5              -> 5 builds each (default 3)
    pixi run benchmark-compile --breakdown use_ui
    pixi run benchmark-compile --against main        -> this checkout beside main

It builds the package once, then builds each program with `mojo build`, one
after another, each build missing the compiler's cache (a fresh, empty
MODULAR_CACHE_DIR), and prints the median build time, the spread of the runs,
and how many functions the program's LLVM IR defines. The programs are three
baselines (an empty `main`, a `main` that only imports Create, and
lib/examples/hello), one program for each package (lib/benchmarks/compile/use_*.mojo)
and lib/benchmarks/compile/everything.mojo, which calls them all. Each row also
shows its difference from `imports`, which is what the program's own use of
Create costs. A program is named by its file's stem in lib/benchmarks/compile, or
`hello`, or given as a path to any `.mojo` file.

`--breakdown FILE` shows where one program's time goes: the compiler's largest
passes (from `--mlir-timing`), and its IR functions counted by package. A
function counts for the package its own name is in and for every Create
package its name mentions, such as `List[Command]` for `drawing` as well as
`std`, so the counts overlap.

`--against REF` measures whether a change makes compiling faster. It checks
REF out into a temporary worktree and builds its package too, then builds
this checkout's programs against both packages, alternating between them, and
prints both columns and their difference. The programs are the same on both
sides, so the difference is the library's alone. A program that uses a name
REF doesn't have shows as not building there, and the compiler's error is
printed. A program that doesn't build against this checkout stops the run.

It is not run in CI: build times on shared runners vary too much to check
against. Compare two builds on the same machine instead.
"""

import argparse
import json
import os
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROGRAMS = ROOT / "lib" / "benchmarks" / "compile"
HELLO = ROOT / "lib" / "examples" / "hello" / "main.mojo"
BASELINE = PROGRAMS / "imports.mojo"


def default_programs() -> list[Path]:
    """The baselines, hello, each package's program, and everything.mojo."""
    packages = sorted(PROGRAMS.glob("use_*.mojo"))
    return [PROGRAMS / "empty.mojo", PROGRAMS / "imports.mojo", HELLO, *packages,
            PROGRAMS / "everything.mojo"]


def resolve(argument: str) -> Path:
    """The program `argument` names: a path to a `.mojo` file, `hello`, or
    the stem of a file in lib/benchmarks/compile. Raises, listing the names, if
    it names none, which argparse reports with the usage."""
    if argument.endswith(".mojo"):
        path = Path(argument)
        if not path.is_file():
            raise argparse.ArgumentTypeError(f"no such file: {argument}")
        return path
    if argument == "hello":
        return HELLO
    path = PROGRAMS / f"{argument}.mojo"
    if not path.is_file():
        names = ["hello"] + sorted(p.stem for p in PROGRAMS.glob("*.mojo"))
        raise argparse.ArgumentTypeError(f"no such program: {argument}; the programs are {', '.join(names)}")
    return path


def build_package(root: Path, out: Path) -> None:
    """Builds the package of the checkout at `root` into `out`, or stops. The
    checkout may keep the library in `lib/` or, from before the repository
    held more than the library, at its root; one from before
    `scripts/build.sh` is packaged with `mojo package`."""
    library = root / "lib" if (root / "lib" / "src" / "create").is_dir() else root
    build = library / "scripts" / "build.sh"
    if build.exists():
        command = ["sh", str(build.relative_to(root)), "package", str(out)]
    else:
        out.mkdir(parents=True, exist_ok=True)
        source = library / "src" / "create"
        command = ["mojo", "package", str(source.relative_to(root)), "-o", str(out / "create.mojoc")]
    result = subprocess.run(command, cwd=root, capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"{result.stderr}\nThe library in {root} does not compile; nothing was measured.")


class BuildError(Exception):
    """A program that doesn't build, with the compiler's output."""


def mojo_build(package: Path, program: Path, out: Path, *flags: str) -> float:
    """Builds `program` against `package` with an empty cache, and returns the
    seconds it took; raises `BuildError` when the build fails."""
    with tempfile.TemporaryDirectory() as cache:
        environment = dict(os.environ, MODULAR_CACHE_DIR=cache)
        start = time.perf_counter()
        result = subprocess.run(
            ["mojo", "build", "-I", str(package), *flags, str(program), "-o", str(out)],
            env=environment, capture_output=True, text=True,
        )
        seconds = time.perf_counter() - start
    if result.returncode != 0:
        raise BuildError(f"{relative(program)} does not build:\n{result.stdout}{result.stderr}")
    return seconds


def ir_functions(package: Path, program: Path, work: Path) -> list[str]:
    """The names of the functions `program`'s LLVM IR defines."""
    ir = work / "program.ll"
    mojo_build(package, program, ir, "--emit", "llvm")
    names = []
    for line in ir.read_text().splitlines():
        if line.startswith("define "):
            match = re.search(r'@("(?:[^"\\]|\\.)*"|[\w.$]+)', line)
            names.append(match.group(1).strip('"') if match else line)
    return names


def measure(package: Path, program: Path, runs: int, work: Path) -> dict:
    """The program's build times and IR function count."""
    times = [mojo_build(package, program, work / "program") for _ in range(runs)]
    return {"times": times, "functions": len(ir_functions(package, program, work))}


def compare(ref: str, reference: Path, package: Path, program: Path, runs: int,
            work: Path) -> list:
    """The program measured against the package of `ref`, `reference`, and this
    checkout's, its builds alternating between them so a machine that slows
    down slows both alike. The reference's result is None, with the
    compiler's error printed, if the program doesn't build against it; a
    program that doesn't build against this checkout raises `BuildError`."""
    results: list = [{"times": []}, {"times": []}]
    for _ in range(runs):
        for index, against in enumerate((reference, package)):
            if results[index] is None:
                continue
            try:
                results[index]["times"].append(mojo_build(against, program, work / "program"))
            except BuildError as error:
                if against == package:
                    raise
                print(f"Against {ref}: {error}\n", file=sys.stderr)
                results[index] = None
    for index, against in enumerate((reference, package)):
        if results[index] is not None:
            results[index]["functions"] = len(ir_functions(against, program, work))
    return results


def relative(path: Path) -> str:
    try:
        return str(path.resolve().relative_to(ROOT))
    except ValueError:
        return str(path)


def label(path: Path) -> str:
    """A program's short name: `hello` for the example, otherwise its file's stem."""
    return "hello" if path.resolve() == HELLO else path.stem


def print_table(programs: list[Path], results: list[dict]) -> None:
    baseline = next((r for p, r in zip(programs, results)
                     if p.resolve() == BASELINE.resolve()), None)
    rows = [("Program", "Build (s)", "Spread (s)", "vs imports (s)", "IR functions",
             "vs imports")]
    for program, result in zip(programs, results):
        median = statistics.median(result["times"])
        spread = f"{min(result['times']):.2f}–{max(result['times']):.2f}"
        if baseline is None:
            time_delta = function_delta = ""
        else:
            time_delta = f"{median - statistics.median(baseline['times']):+.2f}"
            function_delta = f"{result['functions'] - baseline['functions']:+d}"
        rows.append((label(program), f"{median:.2f}", spread, time_delta,
                     str(result["functions"]), function_delta))
    print_rows(rows)


def print_comparison(reference: str, programs: list[Path], results: list[list]) -> None:
    rows = [("Program", f"{reference} (s)", "this (s)", "change (s)", "change",
             f"{reference} functions", "this functions", "change")]
    for program, (before, after) in zip(programs, results):
        if before is None:
            rows.append((label(program), "not on " + reference, f"{statistics.median(after['times']):.2f}",
                         "", "", "", str(after["functions"]), ""))
            continue
        old, new = statistics.median(before["times"]), statistics.median(after["times"])
        rows.append((label(program), f"{old:.2f}", f"{new:.2f}", f"{new - old:+.2f}",
                     f"{(new - old) / old:+.1%}", str(before["functions"]),
                     str(after["functions"]), f"{after['functions'] - before['functions']:+d}"))
    print_rows(rows)


def print_rows(rows: list[tuple]) -> None:
    widths = [max(len(row[i]) for row in rows) for i in range(len(rows[0]))]
    for index, row in enumerate(rows):
        cells = [row[0].ljust(widths[0])] + [cell.rjust(width)
                                             for cell, width in zip(row[1:], widths[1:])]
        print("  ".join(cells))
        if index == 0:
            print("  ".join("-" * width for width in widths))


def packages_of(name: str) -> set[str]:
    """The packages a function's symbol counts for: the one its own name is
    in, and every Create package it mentions."""
    own = re.match(r"(create::\w+|\w+)", name)
    found = {own.group(1) if own else "other"}
    found.update(re.findall(r"create::[a-z_]+", name))
    if found & {"std", "stdlib"}:
        found -= {"stdlib"}
        found.add("std")
    return found


def breakdown(package: Path, program: Path, work: Path) -> None:
    """Prints `program`'s largest compiler passes and its IR functions by package."""
    timing = work / "timing.json"
    seconds = mojo_build(package, program, work / "program", "--mlir-timing",
                         "--mlir-timing-display", "list", "--timing-json",
                         "--timing-file", str(timing))
    passes = [entry for entry in json.loads(timing.read_text()).get("mlir", [])
              if entry["name"] not in ("root", "Total")
              and not entry["name"].startswith(("Pipeline Collection", "'"))]
    passes.sort(key=lambda entry: entry["wall"]["duration"], reverse=True)
    print(f"{relative(program)}: built in {seconds:.2f} s\n")
    print("The compiler's largest passes (wall time):\n")
    # "Rest" is the time outside the MLIR passes: mostly LLVM's optimisation
    # and code generation, and linking.
    print_rows([("Pass", "Seconds", "Share")] + [
        ("Rest (mostly LLVM)" if entry["name"] == "Rest" else entry["name"], f"{entry['wall']['duration']:.2f}",
         f"{entry['wall']['percentage']:.1f}%") for entry in passes[:12]])

    names = ir_functions(package, program, work)
    counts = Counter(owner for name in names for owner in packages_of(name))
    print(f"\nIR functions by package ({len(names)} in all; a function can count for "
          "several):\n")
    print_rows([("Package", "Functions")] + [
        (owner, str(count)) for owner, count in counts.most_common()])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("programs", nargs="*", type=resolve,
                        help="the programs to build, by name or path (default: all of them)")
    parser.add_argument("--runs", type=int, default=3, help="builds of each program")
    parser.add_argument("--breakdown", type=resolve, metavar="PROGRAM",
                        help="show where PROGRAM's compile time goes")
    parser.add_argument("--against", metavar="REF",
                        help="build the programs against REF's library too, and compare")
    arguments = parser.parse_args()
    if arguments.runs < 1:
        parser.error("--runs must be 1 or more")
    if arguments.against and arguments.breakdown:
        parser.error("--against and --breakdown can't be used together")

    work = Path(tempfile.mkdtemp())
    reference = work / "reference"
    try:
        package = work / "package"
        build_package(ROOT, package)
        if arguments.breakdown:
            breakdown(package, arguments.breakdown, work)
            return
        programs = arguments.programs or default_programs()
        if arguments.against:
            checkout = subprocess.run(
                ["git", "worktree", "add", "--detach", str(reference), arguments.against],
                cwd=ROOT, capture_output=True, text=True)
            if checkout.returncode != 0:
                sys.exit(checkout.stderr)
            build_package(reference, work / "reference-package")
        results = []
        for program in programs:
            print(f"building {relative(program)}…", file=sys.stderr)
            if arguments.against:
                results.append(compare(arguments.against, work / "reference-package", package, program,
                                       arguments.runs, work))
            else:
                results.append(measure(package, program, arguments.runs, work))
        if arguments.against:
            print_comparison(arguments.against, programs, results)
        else:
            print_table(programs, results)
    except BuildError as error:
        sys.exit(str(error))
    finally:
        if reference.exists():
            subprocess.run(["git", "worktree", "remove", "--force", str(reference)],
                           cwd=ROOT, capture_output=True)
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
