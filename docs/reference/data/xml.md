# XML

```mojo
struct XML
```

An XML element: a name, attributes, and the elements and text inside it.

Loaded or parsed, a document is its root element. Attributes are read
by name with the same verbs as a `TableRow`'s cells, and child elements
by name with `child` and `children`, each a handle into the same
document, so reading a nested element copies nothing:

```mojo
var map = XML.load("map.tmx")
var width = map.int("width")
for layer in map.children("layer"):
    print(layer.string("name"), layer.child("data").text())
```

A handle edits the document it points into, as a `JSON` value does, so
an element read from a document **aliases** it. Copying a handle, or a
list of them, copies the handle, not the element. `detach()` gives an
independent one.

Built from nothing, `XML(name)` is an element of its own, filled with
`set` and `append`:

```mojo
var scores = XML("scores")
var entry = scores.append("score", {"name": "Ada", "points": 1200})
entry.append("note").set_text("first try")
scores.save("scores.xml")
```

Names are read and written as the file has them, a namespace's prefix
included, such as `svg:path` or `xlink:href`. Prints as compact XML text,
with `�` for a character XML has no way to write.

Reading an attribute or child element that is missing, or a value
that can't be read as the type asked for, raises an error naming the
element, and the file, line, and column it starts at.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, name: String)
```

An element named `name`, with no attributes or children, as a document of its own.

`name` must be an XML name: a letter, `_`, or `:`, then letters,
digits, `-`, `.`, `_`, or `:`. Any other name stops the program.

```mojo
@staticmethod
def __init__(out self, name: String, attributes: Dict[String, TextValue])
```

An element named `name` with these attributes, in order, such as `XML("score", {"name": "Ada", "points": 1200})`.

Each attribute's name must be an XML name, as `name` must; any other
stops the program.

```mojo
@staticmethod
def __init__(out self, *, copy: Self)
```

Another handle to the same element in the same document.

### `load`

```mojo
@staticmethod
def load(path: String) raises -> Self
```

Load an XML file, giving its root element. Syntax errors end with `path:line:column`.

A relative `path` is resolved against the directory of the calling
source file, not the working directory, as `Image.load`'s is.

### `parse`

```mojo
@staticmethod
def parse(text: String) raises -> Self
```

Parse XML text already in memory, giving its root element.

## Methods

### `detach`

```mojo
def detach(self) -> Self
```

A copy of this element as a document of its own, which changes apart from this one. Only what the element holds is copied, so the values an edit replaced are left behind.

### `name`

```mojo
def name(self) -> String
```

The element's name, as the document writes it.

### `has_attribute`

```mojo
def has_attribute(self, attribute: String) -> Bool
```

Whether the element has the named attribute.

### `attributes`

```mojo
def attributes(self) -> List[String]
```

The names of the element's attributes, in the order the document has them.

### `string`

```mojo
def string(
    self,
    attribute: String,
    *,
    default: Optional[String] = None,
) raises -> String
```

The named attribute's value, as written, its entities decoded.

An element without the attribute reads as `default`, or raises if
none is given.

### `float`

```mojo
def float(self, attribute: String, *, default: OptionalNumber = None) raises -> Float64
```

The named attribute's value, parsed as a number.

An element without the attribute reads as `default`, or raises if
none is given. An attribute that is there but doesn't parse always
raises.

```mojo
def float(self) raises -> Float64
```

The text inside the element, parsed as a number, as in `<speed>2.5</speed>`.

### `int`

```mojo
def int(self, attribute: String, *, default: Optional[Int] = None) raises -> Int
```

The named attribute's value, parsed as a whole number. One written as a float, such as `3.0` or `3e2`, is whole too, and one with a fraction, such as `1.5`, raises.

An element without the attribute reads as `default`, or raises if
none is given. An attribute that is there but doesn't parse always
raises.

```mojo
def int(self) raises -> Int
```

The text inside the element, parsed as a whole number, as an attribute's value is.

### `bool`

```mojo
def bool(self, attribute: String, *, default: Optional[Bool] = None) raises -> Bool
```

The named attribute's value, parsed as `true` or `1`, or `false` or `0`, in any case.

An element without the attribute reads as `default`, or raises if
none is given. An attribute that is there but doesn't parse always
raises.

```mojo
def bool(self) raises -> Bool
```

The text inside the element, parsed as `true` or `1`, or `false` or `0`, in any case.

### `set`

```mojo
def set(self, attribute: String, value: TextValue)
```

Set the named attribute to a string, a number, or `True` or `False`, which is written `true` or `false`, adding it last if it is new.

`attribute` must be an XML name, as `XML(name)`'s must; any other
stops the program.

### `remove_attribute`

```mojo
def remove_attribute(self, attribute: String) raises
```

Remove the named attribute; raises if the element has none.

### `has_child`

```mojo
def has_child(self, name: String) -> Bool
```

Whether the element has a child element named `name`.

### `child`

```mojo
def child(self, name: String) raises -> Self
```

The first child element named `name`; raises if there is none.

### `children`

```mojo
def children(self) -> List[Self]
```

Every child element, in order. Text between them is left out: `text()` reads it.

```mojo
def children(self, name: String) -> List[Self]
```

Every child element named `name`, in order.

### `find_all`

```mojo
def find_all(self, name: String) -> List[Self]
```

Every element named `name` inside this one, at any depth, in the order the document has them. The element itself isn't included.

### `text`

```mojo
def text(self) -> String
```

All the text inside the element, in order, that of the elements inside it included, with its entities decoded: `<p>a <b>bold</b> word</p>` reads as `a bold word`. `float()`, `int()`, and `bool()` read it as a number or a bool.

### `set_text`

```mojo
def set_text(self, value: TextValue)
```

Replace everything inside the element, child elements included, with a string, a number, or `True` or `False`, which is written `true` or `false`.

### `append`

```mojo
def append(self, name: String) -> Self
```

Add an empty element named `name` after the element's children, and give it, to fill in.

`name` must be an XML name, as `XML(name)`'s must; any other stops
the program.

```mojo
def append(self, name: String, attributes: Dict[String, TextValue]) -> Self
```

Add an element named `name` with these attributes after the element's children, and give it.

Each name must be an XML name, as `XML(name, attributes)`'s must;
any other stops the program.

```mojo
def append(self, element: Self)
```

Add a copy of `element`, and everything inside it, after the element's children.

To change the copy afterwards, reach it through this element, as
with `children()`: changing `element` doesn't change it.

### `append_text`

```mojo
def append_text(self, text: String)
```

Add `text` after the element's children, for text between elements, as in `<p>a <b>bold</b> word</p>`.

### `remove`

```mojo
def remove(self, element: Self)
```

Remove a child element. `element` must be one of this element's children, from `child`, `children`, or `append`; any other stops the program.

### `save`

```mojo
def save(self, path: String, *, indent: Int = Int(2)) raises
```

Write the element to an XML file, with the XML declaration first.

An element holding only elements has each on a line of its own,
indented `indent` spaces a level; one holding text is written on
one line, as it is, so its text is saved unchanged. 0 writes it all
on one line, as it prints. A negative `indent` stops the program.
Raises for text or an attribute holding a character XML has no way
to write, such as most control characters. A relative `path` is
resolved against the directory of the calling source file, as
`load`'s is.

### `format`

```mojo
def format(self, *, indent: Int = Int(2)) -> String
```

The element as XML text, each element on a line of its own where that leaves its text unchanged, indented `indent` spaces a level, as `save` writes it, but without the XML declaration; 0 gives it all on one line, as it prints.

A character XML has no way to write is written as `�`. A negative
`indent` stops the program.
