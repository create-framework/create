"""The error for `Float64` maths in a shader that is compiled for the graphics
card, which may have no `Float64` at all."""

from std.sys.info import is_gpu


@always_inline
def refuse_on_gpu[name: StaticString, fix: StaticString]():
    """Refuse to compile the caller, `name`, as code for the graphics card,
    with a message that ends with `fix`. The same call on the CPU compiles."""
    comptime assert not is_gpu(), String(
        "a shader calculates in Float32, but this `",
        name,
        "` calculates in Float64: ",
        fix,
    )


@always_inline
def refuse_float64_on_gpu[name: StaticString]():
    """`refuse_on_gpu` for a maths function given a `Float64`, or a number
    written out on its own, which counts as one."""
    refuse_on_gpu[
        name, "give it a Float32, as in `sin(Float32(1))` for `sin(1)`"
    ]()
