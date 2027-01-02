# Text

`canvas.text` draws text, and like a shape it is drawn in the current style and transform. This page
explains how to choose a font and its size, weight, and slant, how text is placed, by its box or its
baseline, and how to draw text over several lines, set how far apart they are, and wrap text to fit
a column.

## Drawing text

`canvas.text(text, position)` draws `text` centred on `position`, in the current text style:

```mojo
# In `update`:
canvas.text_color(Color.WHITE)
canvas.font_size(32)
canvas.text("Hello", (0, 0))
```

The text can also be a number, or any other value that can be printed, and is drawn as `print` would
write it. `canvas.text(score, (0, 0))` draws the value of `score`, and a string written with a `t`
before it puts values inside text:

```mojo
# In `update`, with a `score: Int` field:
canvas.text(t"Score: {self.score}", (0, 100))
```

Text has its own colour, set by `text_color`, separate from the fill and the stroke: `fill` never
colours text. Until you set it, text is in the colour scheme's text colour, `ColorRole.ON_SURFACE`
(see [Style](style.md#defaults)).

**A `Text` is a piece of text as a value**, placed in the world as a shape is: `Text("Score", (0,
200))`, with a `width` to wrap at if you give one. `canvas.draw(text)` draws what `canvas.text`
draws, so a `Text` can be kept in a field and be one part of a [type of your
own](canvas.md#your-own-types), drawn beside its shapes in a style of its own:

```mojo
# In a `Drawable`'s `draw`, with `plate: Rectangle` and `text: Text` fields:
canvas.draw(self.plate)
with canvas.style(text_color=Color.WHITE):
    canvas.draw(self.text)
```

How big a `Text` is depends on the font it is drawn in, so the canvas measures it:
`canvas.bounds(text)` is the rectangle it covers in the current style, placed by its alignment, and
`canvas.bounds(text, style=heading)` the one it covers in the style `heading`. A plate behind a
caption takes one line to measure:

```mojo
# In `update`, with a `caption: Text` field:
var plate = canvas.bounds(self.caption).inset(-8)
with canvas.style(fill=Color.BLACK, text_color=Color.WHITE):
    canvas.draw(plate)
    canvas.draw(self.caption)
```

## Fonts

Fonts are part of the style: set one with `canvas.font(f)`, `Style(font=f)`, or `with
canvas.style(font=f):`. Its size (`font_size`), weight (`font_weight`) and slant (`italic`) are set
the same way:

```mojo
# In `__init__`, loading the `title_font` field:
var title_font = Font.load("fonts/Title.ttf")

# In `update`:
with canvas.style(font=self.title_font, font_size=48, font_weight=FontWeight.BOLD):
    canvas.text("Game over", (0, 0))
```

- `Font.load(path)` reads a TrueType or OpenType file. A relative path is relative to the source
  file that makes the call (see [File paths](../data/files.md#file-paths)).
- A `Font` is kept as a field, like an `Image`: it is a shared asset, cheap to copy, and closed when
  its last copy goes.
- With no font set, text is in Noto Sans, which comes with Create. A character the font lacks,
  whether it is Noto Sans or one you loaded, is drawn from a font that has it: Noto Sans first, then
  Noto Sans Symbols. So an accented letter or an arrow still shows in a display font that has only
  the alphabet.
- Different `text` calls in one frame can use different fonts, and switching fonts costs nothing.
  Like every style call, `canvas.font` lasts for every frame when set in `__init__`, and until the
  end of the frame when set in `update`.

## Italic

`canvas.enable_italic()`, or `italic=True` in a style, slants the text, whatever the font, and
`canvas.disable_italic()` sets it upright again. `canvas.italic(quoted)` takes a condition instead:

```mojo
# In `update`:
with canvas.style(italic=True):
    canvas.text("Chapter one", (0, 40))
canvas.text("It was a dark and stormy night.", (0, 0))  # upright again
```

The text takes its slant from the best source the font has:

1. A separate italic file, loaded with `Font.load(path, italic_path=...)`. The packaged Noto Sans
   ships its italic this way.
2. Otherwise, an italic or slant axis in the font file itself (a variable font's `ital` or `slnt`).
3. Otherwise, its upright letters, sheared 12°.

Letters drawn from a fallback font slant too, so symbols from Noto Sans Symbols, which has no
italic, come out sheared. Weights apply to italic text just as to upright text. `text_width` ignores
the slant, as in CSS, so italic text can stick out slightly past the width it reports.

## Alignment

`canvas.text_alignment(TextAlign.CENTER)`, the default, centres the text on its position, like every
shape. Eight other values name the point of the text's box that lands on the position: `TOP`,
`BOTTOM`, `LEFT`, and `RIGHT` are the middles of its edges, and `TOP_LEFT`, `TOP_RIGHT`,
`BOTTOM_LEFT`, and `BOTTOM_RIGHT` its corners. So `TextAlign.TOP_LEFT` puts the text's top-left
corner on the position, and the text hangs below it and to its right.

**To line up text of different sizes, place it by its baseline**, the line its letters stand on. The
tail of a "g" or a "y" hangs below the baseline, so the bottom of a large word's box is further
below its letters than the bottom of a small one's, and two words placed by `BOTTOM_LEFT` don't
stand on one line. `TextAlign.BASELINE_LEFT`, `BASELINE`, and `BASELINE_RIGHT` put the left end, the
middle, and the right end of the baseline on the position instead:

```mojo
# In `update`, with a `points: Int` field: a large number, and a small
# word standing on the same line.
var corner = Point(-100, 0)
canvas.text_alignment(TextAlign.BASELINE_LEFT)
canvas.font_size(64)
canvas.text(self.points, corner)
var end = corner + Vector(canvas.text_width(self.points) + 8, 0)
canvas.font_size(16)
canvas.text("points", end)
```

`canvas.text_ascent()` is how far the current font reaches above the baseline, and
`canvas.text_descent()` how far below it. Together they are the height of one line. They belong to
the font and its size rather than to any word, so they are the same for "ace" as for "Ég".

## Several lines

A newline (`"\n"`, or `"\r\n"`) in the string starts a new line, the font's line height below the
last. `text_alignment` places each line separately from side to side, but places the block of lines
as a whole up and down: `TOP` aligns the top of the first line, and `BOTTOM` the bottom of the last.
`canvas.text_width(string)` is the width of the widest line, and `canvas.text_height(string)` the
height of the whole block, from the top of the first line's tallest letters to the bottom of the
last line's lowest:

```mojo
# In `update`: a two-line caption hanging from the top-left corner,
# and a line under it.
var caption = "Level 1\nThe caves"
var corner = Point(canvas.left() + 20, canvas.top() - 20)
canvas.text_alignment(TextAlign.TOP_LEFT)
canvas.text(caption, corner)
var under = corner.y - canvas.text_height(caption) - 4
canvas.line((corner.x, under), (corner.x + canvas.text_width(caption), under))
```

**Line spacing** is how far apart the lines are, as a multiple of the font's own line height.
`canvas.line_spacing(1.5)`, or `line_spacing=1.5` in a style, puts half a line of extra space
between them, and a number below 1 draws them closer together. `canvas.text_line_height()` is the
distance from one baseline to the next with the spacing counted, so text drawn that far below
another piece looks like its next line:

```mojo
# In `update`: a title, and a line of its own colour under it.
canvas.line_spacing(1.2)
canvas.text("The caves", (0, 0))
canvas.text_color(Color.GRAY)
canvas.text("Level 1", (0, -canvas.text_line_height()))
```

A tab (`"\t"`) is drawn as four spaces.

## Wrapping

`canvas.text(text, position, width=w)` also wraps each line so that it is at most `w` units wide,
breaking it at the last space that fits and dropping the spaces at the break. A word wider than `w`
on its own is broken between its letters. Newlines still start new lines, and every line is still
aligned on its own. So with `TextAlign.TOP_LEFT` the text hangs from `position`, with a straight
left edge and a ragged right one. `canvas.text_width(text, width=w)` and `canvas.text_height(text,
width=w)` measure the wrapped block:

```mojo
# In `update`: a paragraph in a 300-unit column, a panel behind it.
var story = "The caves run deeper than the old maps show, and nobody who went down came back."
canvas.text_alignment(TextAlign.TOP_LEFT)
var corner = Point(canvas.left() + 20, canvas.top() - 20)
var height = canvas.text_height(story, width=300)
canvas.fill(Color(0, 0, 0, 160))
canvas.rectangle((corner.x + 150, corner.y - height / 2), 300, height)
canvas.text_color(Color.WHITE)
canvas.text(story, corner, width=300)
```

Typing text into a program, rather than drawing it, is in [Typing](../interaction/typing.md).
