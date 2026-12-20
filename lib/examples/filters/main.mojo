"""Image filters: one picture, and a filtered copy of it for each filter.

The picture is drawn once into an offscreen canvas and read back as an
`Image`. Each filter returns a new image and leaves the picture as it was, so
every copy is made once, in `__init__`, and drawn each frame.
"""

from create import *

comptime PICTURE_SIZE = 160
"""The picture's width and height in pixels."""
comptime TILE = 160.0
"""How big each picture is drawn, in design units."""
comptime COLUMN_SPACING = 280.0
"""From one tile's centre to the next across, in design units."""
comptime ROW_SPACING = 210.0
"""From one tile's centre to the next down, in design units."""
comptime CAPTION = ColorRole.ON_SURFACE_VARIANT


struct Filters(Program):
    var pictures: List[Image]
    var captions: List[String]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var picture = painting()
        self.pictures = [
            picture,
            picture.blur(8),
            picture.gray(),
            picture.invert(),
            picture.gray().threshold(0.5),
            picture.posterize(3),
            picture.erode().erode(),
            picture.dilate().dilate(),
            picture.edges(),
        ]
        self.captions = [
            "the picture",
            "blur(8)",
            "gray()",
            "invert()",
            "threshold(0.5)",
            "posterize(3)",
            "erode() twice",
            "dilate() twice",
            "edges()",
        ]

    def update(mut self, mut app: App, mut canvas: Canvas):
        # Three rows of three, the picture itself at the top left.
        for i in range(len(self.pictures)):
            var column = Float64(i % 3 - 1)
            var row = Float64(i // 3 - 1)
            var center = Point(column * COLUMN_SPACING, -row * ROW_SPACING)
            canvas.image(self.pictures[i], center, TILE, TILE)
            with canvas.style(text_color=CAPTION, font_size=16):
                canvas.text(
                    self.captions[i], center + Vector(0, -TILE / 2 - 14)
                )


def painting() raises -> Image:
    """A sky, a sun, two hills, and a word, drawn into an offscreen canvas."""
    var layer = Canvas(PICTURE_SIZE, PICTURE_SIZE)
    var half = Float64(PICTURE_SIZE) / 2

    layer.fill(Gradient.linear(Color.BLUE, Color.CYAN, direction=Vector.DOWN))
    layer.rectangle((0, 0), PICTURE_SIZE, PICTURE_SIZE)

    layer.fill(Color.YELLOW)
    layer.circle((40, 40), 24)

    layer.fill(Color.GREEN)
    layer.circle((-50, -half), 80)
    layer.fill(Color.MAGENTA)
    layer.circle((60, -half - 20), 70)

    with layer.style(text_color=Color.RED, font_size=28):
        layer.text("Create", (-20, 20))

    return layer.snapshot()


def main() raises:
    run[Filters](width=1280, height=720)
