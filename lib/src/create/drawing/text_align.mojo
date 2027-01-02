from create.geometry import Anchor


struct TextAlign(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """Where text sits against its position, and how its lines line up.

    Nine values name a point of the text's box, as an `Anchor` names one of a
    rectangle's, and three more a point of its baseline: the line its letters
    stand on, which the tail of a "g" hangs below.

    | Alignment | On the position |
    |---|---|
    | `TOP_LEFT`, `TOP`, `TOP_RIGHT` | The top of the first line |
    | `LEFT`, `CENTER`, `RIGHT` | The middle of the text (`CENTER` is the default) |
    | `BOTTOM_LEFT`, `BOTTOM`, `BOTTOM_RIGHT` | The bottom of the last line |
    | `BASELINE_LEFT`, `BASELINE`, `BASELINE_RIGHT` | The baseline of the first line |

    The `LEFT` ones start the text at the position, the `RIGHT` ones end it
    there, and the rest centre it. Each line of a longer text is placed that
    way on its own, so `TOP_LEFT` gives it a straight left edge.

    Use the baseline to stand pieces of text in different sizes or fonts on
    one line. The box leaves room below the letters for their tails, more of
    it the larger the text, so `BOTTOM` doesn't line them up.

    Set with `canvas.text_alignment(alignment)`, `Style(text_alignment=)`, or
    `canvas.style(text_alignment=)`.
    """

    var value: Int

    comptime TOP = TextAlign(0)
    comptime CENTER = TextAlign(1)
    comptime BOTTOM = TextAlign(2)
    comptime LEFT = TextAlign(3)
    comptime RIGHT = TextAlign(4)
    comptime TOP_LEFT = TextAlign(5)
    comptime BOTTOM_LEFT = TextAlign(6)
    comptime TOP_RIGHT = TextAlign(7)
    comptime BOTTOM_RIGHT = TextAlign(8)
    comptime BASELINE = TextAlign(9)
    comptime BASELINE_LEFT = TextAlign(10)
    comptime BASELINE_RIGHT = TextAlign(11)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: TextAlign) -> Bool:
        return self.value == other.value

    def __ne__(self, other: TextAlign) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == TextAlign.TOP:
            writer.write("TextAlign.TOP")
        elif self == TextAlign.CENTER:
            writer.write("TextAlign.CENTER")
        elif self == TextAlign.BOTTOM:
            writer.write("TextAlign.BOTTOM")
        elif self == TextAlign.LEFT:
            writer.write("TextAlign.LEFT")
        elif self == TextAlign.RIGHT:
            writer.write("TextAlign.RIGHT")
        elif self == TextAlign.TOP_LEFT:
            writer.write("TextAlign.TOP_LEFT")
        elif self == TextAlign.BOTTOM_LEFT:
            writer.write("TextAlign.BOTTOM_LEFT")
        elif self == TextAlign.TOP_RIGHT:
            writer.write("TextAlign.TOP_RIGHT")
        elif self == TextAlign.BOTTOM_RIGHT:
            writer.write("TextAlign.BOTTOM_RIGHT")
        elif self == TextAlign.BASELINE:
            writer.write("TextAlign.BASELINE")
        elif self == TextAlign.BASELINE_LEFT:
            writer.write("TextAlign.BASELINE_LEFT")
        elif self == TextAlign.BASELINE_RIGHT:
            writer.write("TextAlign.BASELINE_RIGHT")
        else:
            writer.write("TextAlign(", self.value, ")")

    def _is_baseline(self) -> Bool:
        return (
            self == TextAlign.BASELINE
            or self == TextAlign.BASELINE_LEFT
            or self == TextAlign.BASELINE_RIGHT
        )

    def _anchor(self) -> Anchor:
        """The point of a box it names. For a baseline that is on the bottom
        edge, where a box that says nothing of its text has one: the text
        layout asks `_is_baseline` first."""
        if self == TextAlign.LEFT:
            return Anchor.LEFT
        if self == TextAlign.RIGHT:
            return Anchor.RIGHT
        if self == TextAlign.TOP:
            return Anchor.TOP
        if self == TextAlign.TOP_LEFT:
            return Anchor.TOP_LEFT
        if self == TextAlign.TOP_RIGHT:
            return Anchor.TOP_RIGHT
        if self == TextAlign.BOTTOM or self == TextAlign.BASELINE:
            return Anchor.BOTTOM
        if self == TextAlign.BOTTOM_LEFT or self == TextAlign.BASELINE_LEFT:
            return Anchor.BOTTOM_LEFT
        if self == TextAlign.BOTTOM_RIGHT or self == TextAlign.BASELINE_RIGHT:
            return Anchor.BOTTOM_RIGHT
        return Anchor.CENTER
