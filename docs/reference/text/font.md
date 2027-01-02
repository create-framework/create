# Font

```mojo
struct Font
```

A typeface loaded from a file: an asset, like an `Image`.

`Font.load(path)` opens it once; copies share the open face, so a font
is cheap to keep in a field, a `Style`, or several of each. The face is
closed when the last copy goes. Size and weight are not part of a font:
they come from the style each time text is drawn.

Its italic is the `italic_path` file where one was given, otherwise the
font's own italic axis, otherwise its upright glyphs sheared.

Its weights are its weight axis where it is a variable font. A font with
one weight draws that one, and is thickened from `FontWeight.SEMI_BOLD`
up unless it is bold already.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `DEFAULT = Font(_draws_italic=False, _id=Int(0), _path=String("NotoSans.ttf"), _italic_path=Optional(String("NotoSans-Italic.ttf")))`: The packaged Noto Sans, which text is drawn in until a font is set: `canvas.font(Font.DEFAULT)` goes back to it.

## Constructors

### `load`

```mojo
@staticmethod
def load(path: String, italic_path: Optional[String] = None) raises -> Self
```

Open the face at `path`, and the italic at `italic_path` if given. Raises with the failing file's absolute path if either is missing or cannot be read as a font.

A relative path is resolved against the directory of the calling
source file, not the working directory, as `Image.load`'s is.

## Methods

### `path`

```mojo
def path(self) -> String
```

The file it was loaded from. `DEFAULT`, which comes with Create, gives only its file's name.

### `italic_path`

```mojo
def italic_path(self) -> Optional[String]
```

The file its italic was loaded from, if it was given one.

### `has_glyph`

```mojo
def has_glyph(self, character: String) -> Bool
```

Whether the font itself can draw `character`, such as `"é"`. In a longer string, whether it can draw every character.

`canvas.text` draws a character the font lacks from Noto Sans
Symbols, or as the font's own mark for a missing one.
