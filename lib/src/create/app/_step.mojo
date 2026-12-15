from create.drawing.canvas import Canvas, _PersistentCanvasState
from create.app.context import Context
from ._driver import _Driver


def first_step(
    mut driver: _Driver,
    mut context: Context,
    mut state: _PersistentCanvasState,
) raises:
    """Build the program with `create`, then run frame 1's `update` on the
    same canvas, and hand the frame's recorded state back through `state`.

    Frame 1 is a frame like any other, with `create` run at its start: what
    `create` draws lands under what `update` draws, and the caller presents
    the two together, once. The style and transforms `create` set are reset
    before `update`, which starts from the defaults as in every later frame.
    The clock is not ticked: frame 1 runs at time
    zero, with a `delta` of 0, and the loop starts the clock once this frame
    is presented, so a slow `create` (loading fonts, decoding audio) does not
    land in the next frame's delta.
    """
    context._count_frame()
    # The clock a recording is timed by: render never sees `Context`. Real
    # time, so a GIF plays at the speed the frames were shown.
    state._backend[].captures.clock = context.time.real_elapsed
    var canvas = context._new_canvas(state^)
    try:
        driver.create(context, canvas)
        # `update` starts from the default style, as in every later frame.
        canvas._reset_style_and_transform()
        var drew = _frame(driver, context, canvas)
        state = canvas^._release()
        state.drew = drew
    except e:
        # `state` was moved into the canvas; a raising `create` or `update`
        # must still hand it back, as the caller's `state` outlives this call.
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
    on they must not differ at all, so this and `_frame`, which `first_step`
    shares, are the one copy of what a frame *is*. They live in their own
    module rather than in `run.mojo` because the headless path must not pull
    in the window.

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
    var canvas = context._new_canvas(state^)
    var drew = _frame(program, context, canvas)
    var released = canvas^._release()
    released.drew = drew
    return released^


def _frame(
    mut program: _Driver, mut context: Context, mut canvas: Canvas
) raises -> Bool:
    """A frame's body, on a canvas already built: read the actions, call
    `update`, act on the built-in actions and record the letterbox. Return
    whether `update` drew anything, which `FrameMode.ON_DEMAND` reads."""
    context.input._read_actions()
    var bars = context.window.letterbox_color()
    program.update(context, canvas)
    context._apply_builtin_actions()
    # Read before the letterbox, which the loop records, not the program. A
    # new letterbox colour is a change the frame has to show, as a draw is.
    var drew = canvas._drew() or context.window.letterbox_color() != bars
    # Recorded last, so it doubles as the clip for anything rendered out of
    # bounds: the replay honours the buffer's order.
    canvas._render_letterbox(context.window.letterbox_color())
    return drew
