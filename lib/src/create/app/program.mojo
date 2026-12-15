from create.drawing.canvas import Canvas
from create.app.context import Context


trait Program(Deinitable, Movable):
    """What `run` and `run_headless` drive: `create`, which builds the
    program at the start of frame 1, then `update` once per frame, frame 1's
    included.

    One per-frame method, not two. A separate `render` would have to be handed
    a canvas it may not write to and no input at all, which is what forced a
    program to smuggle a decision from one into the other through a field:
    reading a key in `update` to file a screenshot in `render`, or caching a
    frame rate reading to render it. Deciding and rendering are the same frame's
    work, so they are the same method's.

    There are no event callbacks. Input arrives on the context, as
    `context.input.keyboard`, `context.input.mouse` and `context.input.gamepad(player)`, and
    nowhere else, so there is one place a frame's
    decisions are made and no ordering question between a callback and the
    frame body.
    """

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Self:
        """Build the program at the start of frame 1, as Processing's `setup`
        does.

        Where resources the program drives on its own schedule are
        constructed (images, fonts, sounds, an `Audio` device), and where
        canvas settings that outlive the frame, such as `canvas.set_autoclear_enabled`,
        are set once.

        `canvas` is frame 1's, which the first `update` draws on next and
        which is presented once both have run: what is drawn here shows,
        under what that `update` draws. Create first waits a short time for the window to
        take the size its mode gives it, but the size can still change
        later, so read it every frame rather than keeping it from here (see
        "The window's size" in docs/guide/basics/programs.md). The design
        size and autoscale mode are `run`'s arguments, already in place;
        `context.set_design_size` or `context.set_autoscale` called here
        applies from the next frame, like any dial. `context.time` is zero
        and no key or button is down; `context.time.frame_count()` is 1.
        """
        ...

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        """Advance the program by one frame, and render it.

        Two parameters, two lifetimes. `context` is the run's state: it
        outlives the frame, carries what the loop measured for this one
        (`context.time` and the devices), and takes the dials for the *next*
        one: the autoscale mode, the clear, `quit()`. `canvas` is where this
        frame is drawn: it is built fresh, rendered on, and dropped before
        presentation, so it must not be stored anywhere. The first `update`
        draws frame 1, on the canvas `create` was given, with
        `context.time.frame_count()` 1 and a `context.time.delta` of 0.
        """
        ...
