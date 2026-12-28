"""`Drawable`: a program's own type that draws itself onto a canvas."""

from .canvas import Canvas


trait Drawable:
    """Something that draws itself onto a canvas: a program's own type, made
    of the shapes and curves it draws.

    A shape or a curve needs no `Drawable`: `canvas.draw` draws any of them
    itself. A type of your own is `Drawable` when its `draw` method
    draws its parts:

    ```mojo
    @fieldwise_init
    struct Badge(Drawable):
        var plate: Rectangle
        var disc: Circle

        def draw(self, mut canvas: Canvas):
            canvas.draw(self.plate)
            canvas.draw(self.disc)
    ```

    `badge.draw(canvas)` draws it, and so does `canvas.draw(badge)`. Each part
    is drawn in whatever style and transform the canvas has at the call, as a
    single shape would be. `canvas.draw(badge, style=highlight)` draws it in a
    style, for that call alone.
    """

    def draw(self, mut canvas: Canvas):
        """Draw this onto `canvas`."""
        ...
