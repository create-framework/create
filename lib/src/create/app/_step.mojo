from create.drawing.canvas import Canvas, _PersistentCanvasState
from create.app.context import Context
from ._driver import _Driver


def first_step(
    mut driver: _Driver,
    mut context: Context,
    mut state: _PersistentCanvasState,
) raises:
    """Build the program with `create`, which draws frame 1, and hand its
    recorded state back through `state`.

    `step`'s twin for the frame that has no program yet: the same canvas, the
    same letterbox, so frame 1 is a frame like any other. The clock is not
    ticked: `create` runs at time zero and the loop starts the clock once
    this frame is presented, so a slow `create` (loading fonts, decoding
    audio) does not land in the first `update`'s delta.
    """
    context._count_frame()
    # The clock a recording is timed by: render never sees `Context`. Real
    # time, so a GIF plays at the speed the frames were shown.
    state._backend[].captures.clock = context.time.real_elapsed
    var canvas = context._new_canvas(state^)
    try:
        driver.create(context, canvas)
        canvas._render_letterbox()
        state = canvas^._release()
    except e:
        # `state` was moved into the canvas; a raising `create` must still
        # hand it back, as the caller's `state` outlives this call.
        state = canvas^._release()
        raise e^


def step(
    mut program: _Driver,
    mut context: Context,
    var state: _PersistentCanvasState,
) raises -> _PersistentCanvasState:
    """Advance `program` by one frame and hand its recorded state back.

    The windowed and headless loops differ in how they get a frame started
    (one pumps SDL events and reads a clock, the other counts), but from here
    on they must not differ at all, so this is the one copy of what a frame
    *is*. It lives in its own module rather than in `run.mojo` because the
    headless path must not pull in the window.

    `state` travels in and out because a `Canvas` is a per-frame view: it is
    built for this frame and dropped before the frame is presented. `context`
    is borrowed rather than moved for the opposite reason: it is never a
    `Canvas`'s to own, which is what lets `update` be handed both at once.

    **The caller presents.** A frame ends with the recording complete and the
    state handed back; `state._backend[].present(surface, scale)` is the caller's
    call, not this one's. That keeps the frame body target-agnostic (a GPU
    backend has no `Surface` to name), and it is why `step` grows no second
    target parameter. The
    windowed and headless loops both present through a `Surface` they alone
    know how to build; in the windowed case that is only valid after events
    have been pumped.
    """
    state._backend[].captures.clock = context.time.real_elapsed
    context._read_actions()
    var canvas = context._new_canvas(state^)
    program.update(context, canvas)
    context._apply_builtin_actions()
    # Read before the letterbox, which the loop records, not the program.
    var drew = canvas._drew()
    # Recorded last, so it doubles as the clip for anything rendered out of
    # bounds: the replay honours the buffer's order.
    canvas._render_letterbox()
    var released = canvas^._release()
    released.drew = drew
    return released^
