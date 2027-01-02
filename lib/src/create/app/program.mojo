from create.drawing.canvas import Canvas
from create.app.app import App


trait Program(Deinitable, Movable):
    """What `run` and `run_headless` drive: `__init__`, which builds the
    program at the start of frame 1, then `update` once per frame, frame 1's
    included. A program that only draws a still picture leaves `update` out.

    One per-frame method, not two. A separate `render` would have to be handed
    a canvas it may not write to and no input at all, which is what forced a
    program to smuggle a decision from one into the other through a field:
    reading a key in `update` to file a screenshot in `render`, or caching a
    frame rate reading to render it. Deciding and rendering are the same frame's
    work, so they are the same method's.

    There are no event callbacks. Input arrives on the app, as
    `app.input`, and nowhere else, so there is one place a frame's
    decisions are made and no ordering question between a callback and the
    frame body.
    """

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        """Build the program at the start of frame 1, as Processing's `setup`
        does.

        Where resources the program drives on its own schedule are
        constructed (images, fonts, sounds, an `Audio` device), and where
        canvas settings that outlive the frame, such as
        `canvas.set_autoclear_enabled`, are set once.

        Set every field, by name, before using `self`: a method of the
        program can be called once all of them are set, and not before.

        `canvas` is frame 1's, which the first `update` draws on next and
        which is presented once both have run: what is drawn here shows,
        under what that `update` draws. Create first waits a short time for
        the window to take the size its mode gives it, but the size can
        still change later, so read it every frame rather than keeping it
        from here (see "The window's size" in docs/guide/basics/programs.md).
        The design size and autoscale mode are `run`'s arguments, already in
        place; `app.window.set_design_size` or `app.window.set_autoscale`
        called here applies from the next frame, like any dial. `app.time`
        is zero and no key or button is down; `app.time.frame_count()` is 1.
        """
        ...

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Advance the program by one frame, and render it.

        Two parameters, two lifetimes. `app` is the run's state: it
        outlives the frame, carries what the loop measured for this one
        (`app.time` and the devices), and takes the dials for the *next*
        one: the autoscale mode, the clear, `app.window.close()`. `canvas` is where this
        frame is drawn: it is built fresh, rendered on, and dropped before
        presentation, so it must not be stored anywhere. The first `update`
        draws frame 1, on the canvas `__init__` was given, with
        `app.time.frame_count()` 1 and an `app.time.delta()` of 0.

        Leave it out for a still picture: what `__init__` drew then stays on
        screen, drawn again at the window's new size when that changes, and
        the program waits without using the CPU or the GPU. A program that
        moves, or reads input, needs an `update`.
        """
        canvas._state.still = True
