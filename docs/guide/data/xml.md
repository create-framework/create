# XML

XML is a text format for structured data, written as nested *elements*: `<layer
name="ground">…</layer>` is an element named `layer`, with an *attribute* `name` and, between its
start and end tags, the text and elements inside it. Much of the data a program might draw comes as
XML: a map made in Tiled (`.tmx`), a GPX track of a walk, an RSS feed, a MusicXML score, and every
SVG drawing. This page explains how to read, change, and save XML, and how to build a document from
nothing. For a program's own settings and save games, [JSON](json.md) is simpler.

## Reading XML

`XML` is an element. Loading a file gives its outermost element, the *root*, and every other element
is reached from there:

```mojo
# In `__init__`, with map.tmx as <map width="20"><layer name="ground"><data>1,2,3</data></layer></map>:
var map = XML.load("map.tmx")
var width = map.int("width")  # an attribute, as a whole number
for layer in map.children("layer"):  # the child elements named layer
    print(layer.string("name"), layer.child("data").text())
```

- **Attributes are read by name** with `string`, `float`, `int`, or `bool`, which read the
  attribute's text as written, as a number, as a whole number (`20.0` included), or as true or
  false, as a [table](tables.md)'s cells are read. `bool` takes `true` or `1` and `false` or `0`.
  `attributes()` lists an element's attribute names, in the order the file has them.
- **Elements are reached through each other.** `name()` is an element's name. `child(name)` is its
  first child element of that name, `children(name)` every child element of that name, and
  `children()` all of them. `find_all(name)` is every element of that name inside it, however deep,
  in the order the file has them, such as every `trkpt` point of a GPX track.
- **`text()` is all the text inside an element**, that of the elements inside it included:
  `<p>a <b>bold</b> word</p>` reads as `a bold word`.
- **`float()`, `int()`, and `bool()` without a name read that text** as a number, or as true or
  false: in `<settings><volume>0.8</volume></settings>`, `settings.child("volume").float()` is 0.8.
- **Names are read as written**, a namespace's prefix included: an SVG's `<svg:path>` is
  `child("svg:path")`, and a link in it is `string("xlink:href")`.
- **An element is part of its document, not a copy of it**, as a [JSON](json.md) value is: a change
  made through what `child` or `children` gives changes the document, and `var layer =
  map.child("layer")` doesn't copy. `detach()` makes a separate copy, with everything inside it
  copied too, which changes apart from the document.

## What a file may hold

- **Entities are decoded:** XML's five, `&lt;`, `&gt;`, `&amp;`, `&quot;`, and `&apos;`, and the
  character references, such as `&#233;` and `&#xE9;`, which are both `é`. Any other entity, such as
  HTML's `&nbsp;`, raises an error, since it would be defined in a DTD, which is not read.
- **Text in a CDATA section**, `<![CDATA[…]]>`, is read as text.
- **Comments, processing instructions, and the DOCTYPE are skipped**, so a saved file leaves them
  out.
- **The indentation between elements is dropped.** An element that holds elements, with only
  whitespace between them, loses each run of whitespace with a line break in it, so a file laid out
  one element a line reads as its elements alone. A space between two elements on one line, as in
  `<b>a</b> <i>b</i>`, is kept, and so is all the text of an element with any other text in it.
- **Line breaks are read as `\n`**, however the file writes them, and in an attribute each line
  break or tab is read as a space, as XML has it.

## Missing values

A file may lack an attribute or an element the program expects. Reading an attribute that isn't
there raises an error, and so does `child` when there is no such element. The error names the
element it looked in, and the file, line, and column where that element starts. So give a default,
or check first:

- **`element.int(name, default=0)`** is the attribute as a whole number, or 0 when the element has
  no such attribute. `string`, `float`, and `bool` take a `default` too. An attribute that is there
  but can't be read, such as `width="wide"`, still raises an error.

- **`element.has_attribute(name)`** is whether the element has an attribute of that name, and
  **`element.has_child(name)`** whether it has a child element of that name.
- **`children(name)` and `find_all(name)` give an empty list** when there are none, so a loop over
  them needs no check.

```mojo
# In `__init__`, for each layer of the map:
var visible = layer.bool("visible", default=True)
```

`XML.load` raises an error for a file it can't find or read, and for a file that isn't well-formed
XML, such as one whose end tag doesn't match its start tag. The message ends with the file's path,
and the line and column where reading stopped.

## Changing and building a document

`XML(name)` is a new element with nothing in it; `append(name)` adds an element to the end of
another's and gives it, to fill in. Both take the element's attributes too, as names and values in
`{}`:

```mojo
# In `update`, when the player sets a high score:
var scores = XML("scores")
scores.append(XML("score", {"name": "Ada", "points": 1200}))
scores.append("note").set_text("first try")
scores.save("scores.xml")
```

`scores.xml` then holds:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<scores>
  <score name="Ada" points="1200"/>
  <note>first try</note>
</scores>
```

- **`append(name)` and `append(name, attributes)` give the new element**, to add to: `var entry =
  scores.append("score", {"name": "Ada"})`, then `entry.append("date")`. To add an element with
  nothing more to do to it, append an `XML` built on the spot, as the score is above.
- **`set(name, value)` sets an attribute** to a string, a number, or `True` or `False`, adding it
  after the others, or replacing its value where it is. `remove_attribute(name)` removes one, and
  raises if there is none.
- **`set_text(value)` replaces everything inside an element with text**, given as `set`'s value is,
  and `append_text(text)` adds text after its children, for text between elements: `<p>a <b>bold</b>
  word</p>` is `append_text("a ")`, then `append("b").set_text("bold")`, then `append_text("
  word")`.
- **`append(element)` adds a copy** of an element built elsewhere, with everything inside it.
  Changing the original afterwards doesn't change the copy.
- **`remove(element)` removes a child element**, given as `child` or `children` gave it.
- **A name must be an XML name:** a letter, `_`, or `:`, then letters, digits, `-`, `.`, `_`, or
  `:`. `XML`, `append`, and `set` stop the program for any other name, such as `"two words"`.
- **What XML reserves is escaped when the element is written**, so `a < b` is saved as `a &lt; b`,
  and loads back as `a < b`.
- **A few characters can't be written in XML at all**, not even escaped: control characters other
  than a tab or a line break, such as `\0`. Saving an element that holds one raises an error naming
  the element, and `print` shows `�` in its place.

## Saving

`save(path, indent=2)` writes an element to a file, after the XML declaration, `<?xml version="1.0"
encoding="UTF-8"?>`. An element that holds only elements has each on a line of its own, indented by
2 spaces a level. An element that holds text is written on one line, everything inside it included,
as a line break there would change its text. `indent=0` writes it all on one line, as `print` shows
it. A negative indent stops the program. The save happens whole or not at all, so a crash during it
leaves the old file as it was (see [Saves happen whole](files.md#saves-happen-whole)).

`XML.parse(text)` reads XML from a string rather than a file, and `print(element)` shows an element
as compact XML, on one line. `element.format()` gives it as a string, indented as `save` writes it,
which is easier to read.
