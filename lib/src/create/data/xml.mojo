"""`XML`: an element of an XML document, loaded, parsed, or built."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location

from create._native import Slot, address, check, entry, layout_of
from create._path import _caller_relative, _read_text_file, _write_text_file
from create._stop import _stop
from create.math import OptionalNumber

from ._text import _place, _text_bool, _text_float, _text_int
from .json import _append_utf8
from .text_value import TextValue


comptime _ReadXML = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_xml_load` and `create_xml_parse`: the address of the resolved
path or of the text, of the `Optional[XML]` to read into, the program's
`_XML_LAYOUT`, and the address of the error `String`; `False`, having
written the error, if the file can't be read, the text doesn't parse, or
the layouts differ."""

comptime _SaveXML = def(Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_xml_save`: the `XML`'s address, the resolved path's, the indent,
the program's `_XML_LAYOUT`, and the address of the error `String`;
`False`, having written the error, if the file can't be written or the
layouts differ."""

comptime _XML_LAYOUT = layout_of[XML, _Document, _Node]()
"""The sizes of `XML` and of the document and nodes it shares, as one
number: the program passes it to the library, which refuses a value laid
out differently from its own."""


@fieldwise_init
struct _Node(Copyable, Movable):
    """An element, or a run of text inside one. Children are indices into
    the same document.

    A text node has an empty `name`, which no element has, and its text in
    `text`. An element keeps its attributes as two lists of the same length,
    in the order the document has them, and its children, elements and text
    mixed, in theirs. `line` and `column` are where its tag starts in the
    document's `source`, or 0 for an element the program added.
    """

    var name: String
    var text: String
    var attribute_names: List[String]
    var attribute_values: List[String]
    var children: List[Int]
    var line: Int
    var column: Int

    @staticmethod
    def element(name: String, line: Int = 0, column: Int = 0) -> _Node:
        return _Node(name, "", [], [], [], line, column)

    @staticmethod
    def text_node(text: String) -> _Node:
        return _Node("", text, [], [], [], 0, 0)

    def is_text(self) -> Bool:
        return self.name.byte_length() == 0

    def is_element(self, name: String) -> Bool:
        """Whether this is an element named `name`. No element's name is
        empty, so `""` matches none, rather than every text node."""
        return not self.is_text() and self.name == name

    def attribute(self, name: String) -> Int:
        """The index of the named attribute, or -1 if it has none."""
        for i in range(len(self.attribute_names)):
            if self.attribute_names[i] == name:
                return i
        return -1


struct _Document(Movable):
    """Every node of one XML document, in one list.

    One list rather than elements nested in elements, so a document is few
    allocations and an `XML` can point at any element in it by index: an
    element's children are indices into this list.
    """

    var nodes: List[_Node]
    var source: String
    """The file the document was loaded from, `<input>` for one parsed from
    text, or empty for one the program built."""

    def __init__(out self, var nodes: List[_Node], var source: String = ""):
        self.nodes = nodes^
        self.source = source^


struct XML(Copyable, ImplicitlyCopyable, Movable, Writable):
    """An XML element: a name, attributes, and the elements and text inside
    it.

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
    """

    var _document: ArcPointer[_Document]
    var _index: Int

    def __init__(out self, *, _document: ArcPointer[_Document], _index: Int):
        self._document = _document
        self._index = _index

    @always_inline
    def __init__(out self, name: String):
        """An element named `name`, with no attributes or children, as a
        document of its own.

        `name` must be an XML name: a letter, `_`, or `:`, then letters,
        digits, `-`, `.`, `_`, or `:`. Any other name stops the program.
        """
        _check_name("XML", name, call_location())
        self._document = ArcPointer(_Document([_Node.element(name)]))
        self._index = 0

    @always_inline
    def __init__(out self, name: String, attributes: Dict[String, TextValue]):
        """An element named `name` with these attributes, in order, such as
        `XML("score", {"name": "Ada", "points": 1200})`.

        Each attribute's name must be an XML name, as `name` must; any other
        stops the program.
        """
        _check_name("XML", name, call_location())
        _check_attributes("XML", attributes, call_location())
        self._document = ArcPointer(_Document([_Node.element(name)]))
        self._index = 0
        self._set_all(attributes)

    def __init__(out self, *, copy: Self):
        """Another handle to the same element in the same document."""
        self._document = copy._document
        self._index = copy._index

    def detach(self) -> XML:
        """A copy of this element as a document of its own, which changes
        apart from this one. Only what the element holds is copied, so the
        values an edit replaced are left behind."""
        var nodes = List[_Node]()
        _ = _extract(self._document[].nodes, self._index, nodes)
        var source = self._document[].source
        return XML(_document=ArcPointer(_Document(nodes^, source^)), _index=0)

    @staticmethod
    @always_inline
    def load(path: String) raises -> XML:
        """Load an XML file, giving its root element. Syntax errors end with
        `path:line:column`.

        A relative `path` is resolved against the directory of the calling
        source file, not the working directory, as `Image.load`'s is.
        """
        # The path is resolved here, where the program's line is known; the
        # library reads and parses the file, which a program would
        # otherwise compile.
        var resolved = _caller_relative(path)
        var xml = Slot(Optional[XML]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadXML, "create_xml_load"]()(
                address(resolved),
                xml.address(),
                _XML_LAYOUT,
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("XML.load: ", e)
        var loaded = xml^.take()
        return loaded.take()

    @staticmethod
    def _load(path: String) raises -> XML:
        """`load`, from a path already resolved: the library's half."""
        return _parse(_read_text_file(path), path)

    @staticmethod
    def _parse_here(text: String) raises -> XML:
        """`parse`, without the call's subject: the library's half."""
        return _parse(text, "<input>")

    @staticmethod
    @always_inline
    def parse(text: String) raises -> XML:
        """Parse XML text already in memory, giving its root element."""
        var xml = Slot(Optional[XML]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadXML, "create_xml_parse"]()(
                address(text),
                xml.address(),
                _XML_LAYOUT,
                error.address(),
            )
            check(ok, error^)
        except e:
            raise Error("XML.parse: ", e)
        var parsed = xml^.take()
        return parsed.take()

    def name(self) -> String:
        """The element's name, as the document writes it."""
        return self._node().name

    def has_attribute(self, attribute: String) -> Bool:
        """Whether the element has the named attribute."""
        return self._node().attribute(attribute) >= 0

    def attributes(self) -> List[String]:
        """The names of the element's attributes, in the order the document
        has them."""
        return self._node().attribute_names.copy()

    def string(
        self, attribute: String, *, default: Optional[String] = None
    ) raises -> String:
        """The named attribute's value, as written, its entities decoded.

        An element without the attribute reads as `default`, or raises if
        none is given."""
        try:
            if default and not self.has_attribute(attribute):
                return default.value()
            return self._attribute(attribute)
        except e:
            raise Error("XML.string: ", e)

    def float(
        self, attribute: String, *, default: OptionalNumber = None
    ) raises -> Float64:
        """The named attribute's value, parsed as a number.

        An element without the attribute reads as `default`, or raises if
        none is given. An attribute that is there but doesn't parse always
        raises."""
        try:
            if default and not self.has_attribute(attribute):
                return default.value()
            var text = self._attribute(attribute)
            try:
                return _text_float(text)
            except rule:
                raise self._misfit(attribute, rule)
        except e:
            raise Error("XML.float: ", e)

    def float(self) raises -> Float64:
        """The text inside the element, parsed as a number, as in
        `<speed>2.5</speed>`."""
        try:
            return _text_float(self.text())
        except rule:
            raise Error("XML.float: ", self._misfit_text(rule))

    def int(
        self, attribute: String, *, default: Optional[Int] = None
    ) raises -> Int:
        """The named attribute's value, parsed as a whole number. One
        written as a float, such as `3.0` or `3e2`, is whole too, and one
        with a fraction, such as `1.5`, raises.

        An element without the attribute reads as `default`, or raises if
        none is given. An attribute that is there but doesn't parse always
        raises."""
        try:
            if default and not self.has_attribute(attribute):
                return default.value()
            var text = self._attribute(attribute)
            try:
                return _text_int(text)
            except rule:
                raise self._misfit(attribute, rule)
        except e:
            raise Error("XML.int: ", e)

    def int(self) raises -> Int:
        """The text inside the element, parsed as a whole number, as an
        attribute's value is."""
        try:
            return _text_int(self.text())
        except rule:
            raise Error("XML.int: ", self._misfit_text(rule))

    def bool(
        self, attribute: String, *, default: Optional[Bool] = None
    ) raises -> Bool:
        """The named attribute's value, parsed as `true` or `1`, or `false`
        or `0`, in any case.

        An element without the attribute reads as `default`, or raises if
        none is given. An attribute that is there but doesn't parse always
        raises."""
        try:
            # `Bool(...)`, or the condition would become an `Optional[Bool]`
            # itself, true whenever it holds one.
            if Bool(default) and not self.has_attribute(attribute):
                return default.value()
            var text = self._attribute(attribute)
            try:
                return _text_bool(text)
            except rule:
                raise self._misfit(attribute, rule)
        except e:
            raise Error("XML.bool: ", e)

    def bool(self) raises -> Bool:
        """The text inside the element, parsed as `true` or `1`, or `false` or
        `0`, in any case."""
        try:
            return _text_bool(self.text())
        except rule:
            raise Error("XML.bool: ", self._misfit_text(rule))

    @always_inline
    def set(self, attribute: String, value: TextValue):
        """Set the named attribute to a string, a number, or `True` or
        `False`, which is written `true` or `false`, adding it last if it is
        new.

        `attribute` must be an XML name, as `XML(name)`'s must; any other
        stops the program.
        """
        _check_name("XML.set", attribute, call_location())
        self._set(attribute, String(value))

    def remove_attribute(self, attribute: String) raises:
        """Remove the named attribute; raises if the element has none."""
        ref node = self._node()
        var i = node.attribute(attribute)
        if i < 0:
            raise Error("XML.remove_attribute: ", self._missing(attribute))
        _ = node.attribute_names.pop(i)
        _ = node.attribute_values.pop(i)

    def has_child(self, name: String) -> Bool:
        """Whether the element has a child element named `name`."""
        return self._child(name) >= 0

    def child(self, name: String) raises -> XML:
        """The first child element named `name`; raises if there is none."""
        var index = self._child(name)
        if index < 0:
            raise Error(
                'XML.child: no child element "',
                name,
                '" in <',
                self.name(),
                ">",
                self._place(),
            )
        return self._at(index)

    def children(self) -> List[XML]:
        """Every child element, in order. Text between them is left out:
        `text()` reads it."""
        ref nodes = self._document[].nodes
        var children = List[XML]()
        for child in nodes[self._index].children:
            if not nodes[child].is_text():
                children.append(self._at(child))
        return children^

    def children(self, name: String) -> List[XML]:
        """Every child element named `name`, in order."""
        ref nodes = self._document[].nodes
        var children = List[XML]()
        for child in nodes[self._index].children:
            if nodes[child].is_element(name):
                children.append(self._at(child))
        return children^

    def find_all(self, name: String) -> List[XML]:
        """Every element named `name` inside this one, at any depth, in the
        order the document has them. The element itself isn't included."""
        ref nodes = self._document[].nodes
        var found = List[XML]()
        var pending = _reversed_children(nodes[self._index])
        while len(pending) > 0:
            var at = pending.pop()
            ref node = nodes[at]
            if node.is_text():
                continue
            if node.name == name:
                found.append(self._at(at))
            pending.extend(_reversed_children(node))
        return found^

    def text(self) -> String:
        """All the text inside the element, in order, that of the elements
        inside it included, with its entities decoded: `<p>a <b>bold</b>
        word</p>` reads as `a bold word`. `float()`, `int()`, and `bool()`
        read it as a number or a bool."""
        ref nodes = self._document[].nodes
        var text = String()
        var pending = _reversed_children(nodes[self._index])
        while len(pending) > 0:
            ref node = nodes[pending.pop()]
            if node.is_text():
                text += node.text
            else:
                pending.extend(_reversed_children(node))
        return text^

    def set_text(self, value: TextValue):
        """Replace everything inside the element, child elements included,
        with a string, a number, or `True` or `False`, which is written
        `true` or `false`."""
        var text = String(value)
        var children = List[Int]()
        if text.byte_length() > 0:
            ref nodes = self._document[].nodes
            nodes.append(_Node.text_node(text))
            children.append(len(nodes) - 1)
        self._node().children = children^

    @always_inline
    def append(self, name: String) -> XML:
        """Add an empty element named `name` after the element's children,
        and give it, to fill in.

        `name` must be an XML name, as `XML(name)`'s must; any other stops
        the program.
        """
        _check_name("XML.append", name, call_location())
        return self._append(_Node.element(name))

    @always_inline
    def append(self, name: String, attributes: Dict[String, TextValue]) -> XML:
        """Add an element named `name` with these attributes after the
        element's children, and give it.

        Each name must be an XML name, as `XML(name, attributes)`'s must;
        any other stops the program.
        """
        _check_name("XML.append", name, call_location())
        _check_attributes("XML.append", attributes, call_location())
        var element = self._append(_Node.element(name))
        element._set_all(attributes)
        return element

    def append(self, element: XML):
        """Add a copy of `element`, and everything inside it, after the
        element's children.

        To change the copy afterwards, reach it through this element, as
        with `children()`: changing `element` doesn't change it."""
        var child = self._graft(element)
        self._node().children.append(child)

    def append_text(self, text: String):
        """Add `text` after the element's children, for text between
        elements, as in `<p>a <b>bold</b> word</p>`."""
        if text.byte_length() > 0:
            _ = self._append(_Node.text_node(text))

    @always_inline
    def remove(self, element: XML):
        """Remove a child element. `element` must be one of this element's
        children, from `child`, `children`, or `append`; any other stops the
        program."""
        ref children = self._node().children
        for i in range(len(children)):
            if (
                element._document is self._document
                and children[i] == element._index
            ):
                _ = children.pop(i)
                return
        _stop(
            "XML.remove",
            String(
                "element must be a child of this one, got <",
                element.name(),
                ">",
            ),
            call_location(),
        )

    def write_to[W: Writer](self, mut writer: W):
        _write_element(writer, self._document[].nodes, self._index, 0)

    @always_inline
    def save(self, path: String, *, indent: Int = 2) raises:
        """Write the element to an XML file, with the XML declaration first.

        An element holding only elements has each on a line of its own,
        indented `indent` spaces a level; one holding text is written on
        one line, as it is, so its text is saved unchanged. 0 writes it all
        on one line, as it prints. A negative `indent` stops the program.
        Raises for text or an attribute holding a character XML has no way
        to write, such as most control characters. A relative `path` is
        resolved against the directory of the calling source file, as
        `load`'s is.
        """
        if indent < 0:
            _stop(
                "XML.save",
                String("indent must be 0 or more, got ", indent),
                call_location(),
            )
        var resolved = _caller_relative(path)
        var error = Slot(String())
        try:
            var ok = entry[_SaveXML, "create_xml_save"]()(
                address(self),
                address(resolved),
                indent,
                _XML_LAYOUT,
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("XML.save: ", e)

    def _save(self, path: String, indent: Int) raises:
        """`save`, to a path already resolved."""
        var bad = _forbidden_place(self._document[].nodes, self._index)
        if bad:
            raise Error(
                bad.value(),
                " must not hold a character XML can't write: ",
                path,
            )
        _write_text_file(
            path,
            String(
                '<?xml version="1.0" encoding="UTF-8"?>\n',
                self._format(indent),
                "\n",
            ),
        )

    @always_inline
    def format(self, *, indent: Int = 2) -> String:
        """The element as XML text, each element on a line of its own where
        that leaves its text unchanged, indented `indent` spaces a level, as
        `save` writes it, but without the XML declaration; 0 gives it all on
        one line, as it prints.

        A character XML has no way to write is written as `�`. A negative
        `indent` stops the program.
        """
        if indent < 0:
            _stop(
                "XML.format",
                String("indent must be 0 or more, got ", indent),
                call_location(),
            )
        return self._format(indent)

    def _format(self, indent: Int) -> String:
        var text = String()
        _write_element(text, self._document[].nodes, self._index, indent)
        return text^

    def _node(self) -> ref[self._document[].nodes[0]] _Node:
        return self._document[].nodes[self._index]

    def _at(self, index: Int) -> XML:
        return XML(_document=self._document, _index=index)

    def _attribute(self, attribute: String) raises -> String:
        ref node = self._node()
        var i = node.attribute(attribute)
        if i < 0:
            raise self._missing(attribute)
        return node.attribute_values[i]

    def _missing(self, attribute: String) -> Error:
        return Error(
            "no ", _attribute_of(attribute, self.name()), self._place()
        )

    def _misfit(self, attribute: String, rule: Error) -> Error:
        """The error for an attribute whose value breaks `rule`."""
        return Error(
            _attribute_of(attribute, self.name()), " ", rule, self._place()
        )

    def _misfit_text(self, rule: Error) -> Error:
        """The error for an element whose text breaks `rule`."""
        return Error("the text of <", self.name(), "> ", rule, self._place())

    def _place(self) -> String:
        """Where the element starts in the file it was loaded from, to end
        an error message."""
        ref node = self._node()
        return _place(self._document[].source, node.line, node.column)

    def _set(self, attribute: String, var value: String):
        ref node = self._node()
        var i = node.attribute(attribute)
        if i >= 0:
            node.attribute_values[i] = value^
        else:
            node.attribute_names.append(attribute)
            node.attribute_values.append(value^)

    def _set_all(self, attributes: Dict[String, TextValue]):
        for attribute in attributes.items():
            self._set(attribute.key, String(attribute.value))

    def _child(self, name: String) -> Int:
        """The index of the first child element named `name`, or -1."""
        ref nodes = self._document[].nodes
        for child in nodes[self._index].children:
            if nodes[child].is_element(name):
                return child
        return -1

    def _append(self, var node: _Node) -> XML:
        ref nodes = self._document[].nodes
        nodes.append(node^)
        var child = len(nodes) - 1
        self._node().children.append(child)
        return self._at(child)

    def _graft(self, element: XML) -> Int:
        """Copy `element`'s subtree onto the end of this document; return the
        index of its root.

        Extracted first, so an element from this same document is read whole
        before the list it lives in grows.
        """
        var subtree = List[_Node]()
        _ = _extract(element._document[].nodes, element._index, subtree)
        ref nodes = self._document[].nodes
        var offset = len(nodes)
        for ref node in subtree:
            for ref child in node.children:
                child += offset
            node.line = 0  # its place was in the file it was copied from
            node.column = 0
        nodes.extend(subtree^)
        return offset


def _attribute_of(attribute: String, element: String) -> String:
    return String('attribute "', attribute, '" of <', element, ">")


@always_inline
def _check_name(subject: StaticString, name: String, at: SourceLocation):
    """Stop the program, naming `subject` and the line `at`, unless `name`
    is an XML name."""
    if not _is_name(name):
        _stop(
            subject,
            String('name must be an XML name, got "', name, '"'),
            at,
        )


def _check_attributes(
    subject: StaticString,
    attributes: Dict[String, TextValue],
    at: SourceLocation,
):
    """`_check_name`, for each attribute's name."""
    for name in attributes:
        _check_name(subject, name, at)


def _is_name(name: String) -> Bool:
    """Whether `name` is an XML name: a letter, `_`, or `:`, then letters,
    digits, `-`, `.`, `_`, or `:`. Every byte of a character beyond ASCII
    counts as a letter, as XML allows most of them."""
    var bytes = name.as_bytes()
    if len(bytes) == 0 or not _is_name_start(bytes[0]):
        return False
    for byte in bytes:
        if not _is_name_byte(byte):
            return False
    return True


def _is_name_start(byte: UInt8) -> Bool:
    return (
        (byte >= UInt8(ord("a")) and byte <= UInt8(ord("z")))
        or (byte >= UInt8(ord("A")) and byte <= UInt8(ord("Z")))
        or byte == UInt8(ord("_"))
        or byte == UInt8(ord(":"))
        or byte >= 0x80
    )


def _is_name_byte(byte: UInt8) -> Bool:
    return (
        _is_name_start(byte)
        or (byte >= UInt8(ord("0")) and byte <= UInt8(ord("9")))
        or byte == UInt8(ord("-"))
        or byte == UInt8(ord("."))
    )


def _is_space(byte: UInt8) -> Bool:
    return (
        byte == UInt8(ord(" "))
        or byte == UInt8(ord("\n"))
        or byte == UInt8(ord("\r"))
        or byte == UInt8(ord("\t"))
    )


def _reversed_children(node: _Node) -> List[Int]:
    """A node's children, last first, so a worklist popping them visits
    them in order."""
    var children = List[Int](capacity=len(node.children))
    for i in reversed(range(len(node.children))):
        children.append(node.children[i])
    return children^


struct _Parser:
    var bytes: List[UInt8]
    var position: Int
    var source: String
    var nodes: List[_Node]
    var line: Int
    """The line `marked` is on, which starts at `line_start`."""
    var line_start: Int
    var marked: Int

    def __init__(out self, text: String, source: String):
        self.bytes = List[UInt8](text.as_bytes())
        self.position = 0
        self.source = source
        self.nodes = []
        self.line = 1
        self.line_start = 0
        self.marked = 0
        if (
            len(self.bytes) >= 3
            and self.bytes[0] == 0xEF
            and self.bytes[1] == 0xBB
            and self.bytes[2] == 0xBF
        ):
            self.position = 3

    def fail(self, message: String) -> Error:
        """An error naming where the parser stands, as `source:line:column`."""
        var line = 1
        var line_start = 0
        for i in range(min(self.position, len(self.bytes))):
            if self.bytes[i] == UInt8(ord("\n")):
                line += 1
                line_start = i + 1
        return Error(
            message,
            ": ",
            self.source,
            ":",
            line,
            ":",
            self.position - line_start + 1,
        )

    def at_end(self) -> Bool:
        return self.position >= len(self.bytes)

    def peek(self) -> UInt8:
        return self.bytes[self.position]

    def starts_with(self, word: StaticString) -> Bool:
        var expected = word.as_bytes()
        if self.position + len(expected) > len(self.bytes):
            return False
        for i in range(len(expected)):
            if self.bytes[self.position + i] != expected[i]:
                return False
        return True

    def expect(mut self, byte: StaticString, message: StaticString) raises:
        if not self.starts_with(byte):
            raise self.fail(String(message))
        self.position += byte.byte_length()

    def skip_whitespace(mut self) -> Bool:
        """Move past any whitespace; return whether there was some."""
        var start = self.position
        while not self.at_end() and _is_space(self.peek()):
            self.position += 1
        return self.position > start

    def skip_past(mut self, end: StaticString, what: StaticString) raises:
        """Move past the next `end`, from the start of a comment or another
        construct named `what`; raise if the text has none."""
        var start = self.position
        while not self.at_end():
            if self.starts_with(end):
                self.position += end.byte_length()
                return
            self.position += 1
        self.position = start
        raise self.fail(String("unterminated ", what))

    def skip_misc(mut self) raises:
        """Move past whitespace, comments, and processing instructions, such
        as the XML declaration, outside the root element."""
        while True:
            _ = self.skip_whitespace()
            if self.starts_with("<?"):
                self.skip_past("?>", "processing instruction")
            elif self.starts_with("<!--"):
                self.skip_past("-->", "comment")
            else:
                return

    def skip_doctype(mut self) raises:
        """Move past a document type declaration, its internal subset in
        `[...]` included, which is read no further."""
        var start = self.position
        var depth = 0
        while not self.at_end():
            # A comment or processing instruction in the internal subset may
            # hold a quote or a bracket, so skip it whole.
            if depth > 0 and self.starts_with("<!--"):
                self.skip_past("-->", "comment")
                continue
            if depth > 0 and self.starts_with("<?"):
                self.skip_past("?>", "processing instruction")
                continue
            var c = self.peek()
            if c == UInt8(ord('"')) or c == UInt8(ord("'")):
                self.position += 1
                while not self.at_end() and self.peek() != c:
                    self.position += 1
            elif c == UInt8(ord("[")):
                depth += 1
            elif c == UInt8(ord("]")):
                depth -= 1
            elif c == UInt8(ord(">")) and depth <= 0:
                self.position += 1
                return
            self.position += 1
        self.position = start
        raise self.fail("unterminated DOCTYPE")

    def document(mut self) raises -> Int:
        """Parse the whole text; return the root element's index."""
        self.skip_misc()
        if self.starts_with("<!DOCTYPE"):
            self.skip_doctype()
            self.skip_misc()
        if self.at_end() or self.peek() != UInt8(ord("<")):
            raise self.fail("expected the root element")
        var root = self.element()
        self.skip_misc()
        if not self.at_end():
            raise self.fail("unexpected text after the root element")
        return root

    def add(mut self, var node: _Node) -> Int:
        self.nodes.append(node^)
        return len(self.nodes) - 1

    def name(mut self) raises -> String:
        var start = self.position
        if self.at_end() or not _is_name_start(self.peek()):
            raise self.fail("expected a name")
        while not self.at_end() and _is_name_byte(self.peek()):
            self.position += 1
        return String(unsafe_from_utf8=Span(self.bytes)[start : self.position])

    def start_tag(mut self) raises -> Tuple[Int, Bool]:
        """Parse a start tag, or an empty element's tag, from its `<`;
        return the element's index and whether it was empty, `<name/>`."""
        # Counted on from the last tag, so each byte is looked at once.
        while self.marked < self.position:
            if self.bytes[self.marked] == UInt8(ord("\n")):
                self.line += 1
                self.line_start = self.marked + 1
            self.marked += 1
        var column = self.position - self.line_start + 1
        self.position += 1  # <
        var node = _Node.element(self.name(), self.line, column)
        while True:
            var spaced = self.skip_whitespace()
            if self.at_end():
                raise self.fail("unterminated tag <" + node.name + ">")
            if self.peek() == UInt8(ord("/")):
                self.position += 1
                self.expect(">", 'expected ">" after "/"')
                return (self.add(node^), True)
            if self.peek() == UInt8(ord(">")):
                self.position += 1
                return (self.add(node^), False)
            if not spaced:
                raise self.fail('expected a space, ">", or "/>"')
            var start = self.position
            var attribute = self.name()
            if node.attribute(attribute) >= 0:
                self.position = start
                raise self.fail('repeated attribute "' + attribute + '"')
            _ = self.skip_whitespace()
            self.expect("=", 'expected "=" after an attribute name')
            _ = self.skip_whitespace()
            var value = self.quoted()
            node.attribute_names.append(attribute^)
            node.attribute_values.append(value^)

    def quoted(mut self) raises -> String:
        """Parse an attribute's value in quotes, its entities decoded and
        each line break or tab read as a space, as XML has it."""
        if self.at_end() or (
            self.peek() != UInt8(ord('"')) and self.peek() != UInt8(ord("'"))
        ):
            raise self.fail("expected a value in quotes")
        var quote = self.peek()
        var start = self.position
        self.position += 1
        var out = List[UInt8]()
        while True:
            if self.at_end():
                self.position = start
                raise self.fail("unterminated value")
            var c = self.peek()
            if c == quote:
                self.position += 1
                return String(unsafe_from_utf8=out)
            if c == UInt8(ord("<")):
                raise self.fail('"<" must be written "&lt;" in a value')
            if c == UInt8(ord("&")):
                self.reference(out)
                continue
            if c == UInt8(ord("\r")) and self.starts_with("\r\n"):
                self.position += 1  # a line break written as two bytes
                continue
            if (
                c == UInt8(ord("\n"))
                or c == UInt8(ord("\r"))
                or c == UInt8(ord("\t"))
            ):
                out.append(UInt8(ord(" ")))
            else:
                out.append(c)
            self.position += 1

    def reference(mut self, mut out: List[UInt8]) raises:
        """Decode an entity or character reference, from its `&`, onto
        `out`: the five XML defines, and `&#...;` and `&#x...;`."""
        var start = self.position
        self.position += 1  # &
        if not self.at_end() and self.peek() == UInt8(ord("#")):
            self.position += 1
            var base = 10
            if not self.at_end() and self.peek() == UInt8(ord("x")):
                base = 16
                self.position += 1
            var codepoint = 0
            var digits = 0
            while not self.at_end() and self.peek() != UInt8(ord(";")):
                var digit = _digit(self.peek(), base)
                if digit < 0:
                    self.position = start
                    raise self.fail("expected digits in a character reference")
                codepoint = min(codepoint * base + digit, 0x110000)
                digits += 1
                self.position += 1
            if self.at_end() or digits == 0:
                self.position = start
                raise self.fail('expected ";" to end a character reference')
            self.position += 1  # ;
            if (
                codepoint == 0
                or codepoint >= 0x110000
                or (codepoint >= 0xD800 and codepoint <= 0xDFFF)
            ):
                self.position = start
                raise self.fail("character reference to no character")
            _append_utf8(out, codepoint)
            return
        var name_start = self.position
        while not self.at_end() and _is_name_byte(self.peek()):
            self.position += 1
        var name = String(
            unsafe_from_utf8=Span(self.bytes)[name_start : self.position]
        )
        if self.at_end() or self.peek() != UInt8(ord(";")):
            self.position = start
            raise self.fail('"&" must be written "&amp;"')
        self.position += 1  # ;
        if name == "lt":
            out.append(UInt8(ord("<")))
        elif name == "gt":
            out.append(UInt8(ord(">")))
        elif name == "amp":
            out.append(UInt8(ord("&")))
        elif name == "quot":
            out.append(UInt8(ord('"')))
        elif name == "apos":
            out.append(UInt8(ord("'")))
        else:
            self.position = start
            raise self.fail('unknown entity "&' + name + ';"')

    def element(mut self) raises -> Int:
        """Parse an element and everything inside it, from its `<`; return
        its index.

        A stack of the elements still open takes the place of recursion, so
        a document nested however deep parses. Text is gathered across
        comments and CDATA sections into one node, added when an element
        starts or ends.
        """
        var first = self.start_tag()
        if first[1]:
            return first[0]
        var open: List[Int] = [first[0]]
        var text = List[UInt8]()
        while len(open) > 0:
            var top = open[len(open) - 1]
            if self.at_end():
                raise self.fail(
                    "unterminated element <" + self.nodes[top].name + ">"
                )
            var c = self.peek()
            if c == UInt8(ord("&")):
                self.reference(text)
            elif c != UInt8(ord("<")):
                if c == UInt8(ord("\r")):
                    if not self.starts_with("\r\n"):
                        text.append(UInt8(ord("\n")))
                else:
                    text.append(c)
                self.position += 1
            elif self.starts_with("</"):
                self.flush(text, top)
                self.position += 2
                var start = self.position
                var name = self.name()
                if name != self.nodes[top].name:
                    self.position = start
                    raise self.fail(
                        'expected "</'
                        + self.nodes[top].name
                        + '>", got "</'
                        + name
                        + '>"'
                    )
                _ = self.skip_whitespace()
                self.expect(">", 'expected ">" to end the tag')
                _ = open.pop()
                self.drop_indentation(top)
            elif self.starts_with("<!--"):
                self.skip_past("-->", "comment")
            elif self.starts_with("<![CDATA["):
                var start = self.position
                self.position += 9
                while not self.starts_with("]]>"):
                    if self.at_end():
                        self.position = start
                        raise self.fail("unterminated CDATA section")
                    if not self.starts_with("\r\n"):
                        var byte = self.peek()
                        text.append(
                            UInt8(ord("\n")) if byte
                            == UInt8(ord("\r")) else byte
                        )
                    self.position += 1
                self.position += 3
            elif self.starts_with("<?"):
                self.skip_past("?>", "processing instruction")
            elif self.starts_with("<!"):
                raise self.fail('unexpected "<!" inside an element')
            else:
                self.flush(text, top)
                var child = self.start_tag()
                self.nodes[top].children.append(child[0])
                if not child[1]:
                    open.append(child[0])
        return first[0]

    def flush(mut self, mut text: List[UInt8], parent: Int):
        """Add the text gathered so far, if any, as `parent`'s last child."""
        if len(text) == 0:
            return
        var node = self.add(_Node.text_node(String(unsafe_from_utf8=text)))
        self.nodes[parent].children.append(node)
        text.clear()

    def drop_indentation(mut self, index: Int):
        """Drop the indentation of an element that holds elements and, between
        them, only whitespace: each run of whitespace with a line break in it,
        as a file laid out one element a line has, which no program means to
        read. A run on one line, such as the space in `<b>a</b> <i>b</i>`, is
        kept, and an element with any other text keeps all of it."""
        ref node = self.nodes[index]
        var has_element = False
        for child in node.children:
            ref child_node = self.nodes[child]
            if not child_node.is_text():
                has_element = True
            else:
                for byte in child_node.text.as_bytes():
                    if not _is_space(byte):
                        return
        if not has_element:
            return
        var kept = List[Int]()
        for child in node.children:
            ref child_node = self.nodes[child]
            if not child_node.is_text() or "\n" not in child_node.text:
                kept.append(child)
        self.nodes[index].children = kept^


def _digit(byte: UInt8, base: Int) -> Int:
    """The value of a digit in `base` 10 or 16, or -1 if it isn't one."""
    var c = Int(byte)
    if c >= ord("0") and c <= ord("9"):
        return c - ord("0")
    if base == 16:
        if c >= ord("a") and c <= ord("f"):
            return c - ord("a") + 10
        if c >= ord("A") and c <= ord("F"):
            return c - ord("A") + 10
    return -1


def _parse(text: String, source: String) raises -> XML:
    var parser = _Parser(text, source)
    var root = parser.document()
    var nodes = List[_Node]()
    swap(nodes, parser.nodes)
    return XML(_document=ArcPointer(_Document(nodes^, source)), _index=root)


def _extract(nodes: List[_Node], index: Int, mut out: List[_Node]) -> Int:
    """Copy the subtree under `index` onto the end of `out`, children
    renumbered; return the index of its root there.

    Only what the subtree reaches is copied, so the nodes an edit left
    behind are dropped. A worklist rather than recursion, so a document
    nested however deep copies.
    """
    var root = len(out)
    out.append(nodes[index].copy())
    var sources: List[Int] = [index]
    var targets: List[Int] = [root]
    while len(sources) > 0:
        var source = sources.pop()
        var target = targets.pop()
        var children = List[Int](capacity=len(nodes[source].children))
        for child in nodes[source].children:
            children.append(len(out))
            sources.append(child)
            targets.append(len(out))
            out.append(nodes[child].copy())
        out[target].children = children^
    return root


def _holds_text(node: _Node, nodes: List[_Node]) -> Bool:
    """Whether any of an element's children is text."""
    for child in node.children:
        if nodes[child].is_text():
            return True
    return False


def _write_element[
    W: Writer
](mut writer: W, nodes: List[_Node], index: Int, indent: Int):
    """Write an element as XML text: compact with `indent` 0, else each
    element on a line of its own, nested `indent` spaces a level.

    An element holding text is written on one line, and so is everything
    inside it, since a line break there would add to its text. A stack of
    the elements being written, each with the child it writes next, takes
    the place of recursion, so an element nested however deep writes.
    """
    var open = List[Int]()
    var next = List[Int]()
    var inline = List[Bool]()
    if _write_start(writer, nodes[index]):
        open.append(index)
        next.append(0)
        inline.append(indent == 0 or _holds_text(nodes[index], nodes))
    while len(open) > 0:
        var top = len(open) - 1
        ref node = nodes[open[top]]
        var i = next[top]
        if i == len(node.children):
            _ = open.pop()
            _ = next.pop()
            if not inline.pop():
                _write_break(writer, indent, len(open))
            writer.write("</", node.name, ">")
            continue
        next[top] = i + 1
        var child = node.children[i]
        ref child_node = nodes[child]
        if child_node.is_text():
            _write_escaped(writer, child_node.text, False)
            continue
        if not inline[top]:
            _write_break(writer, indent, len(open))
        if _write_start(writer, child_node):
            open.append(child)
            next.append(0)
            inline.append(inline[top] or _holds_text(child_node, nodes))


def _write_start[W: Writer](mut writer: W, node: _Node) -> Bool:
    """Write an element's start tag, with its attributes; return whether it
    has children, whose end tag comes after them, or was written whole as
    `<name/>`."""
    writer.write("<", node.name)
    for i in range(len(node.attribute_names)):
        writer.write(" ", node.attribute_names[i], '="')
        _write_escaped(writer, node.attribute_values[i], True)
        writer.write('"')
    if len(node.children) == 0:
        writer.write("/>")
        return False
    writer.write(">")
    return True


def _write_break[W: Writer](mut writer: W, indent: Int, depth: Int):
    writer.write("\n", " " * (indent * depth))


def _forbidden_length(bytes: Span[UInt8, _], at: Int) -> Int:
    """The length in bytes of the character at `at` if XML forbids it, even
    as a character reference, or 0 if it doesn't: a control character other
    than a tab, a line feed, or a carriage return, or U+FFFE or U+FFFF."""
    var byte = bytes[at]
    if byte < 0x20:
        return 0 if _is_space(byte) else 1
    if (
        byte == 0xEF
        and at + 2 < len(bytes)
        and bytes[at + 1] == 0xBF
        and bytes[at + 2] >= 0xBE
    ):
        return 3
    return 0


def _holds_forbidden(text: String) -> Bool:
    """Whether `text` holds a character XML forbids."""
    var bytes = text.as_bytes()
    for i in range(len(bytes)):
        if _forbidden_length(bytes, i) > 0:
            return True
    return False


def _forbidden_place(nodes: List[_Node], index: Int) -> Optional[String]:
    """Where the first character XML forbids is under the element `index`, if
    there is one: `attribute "name" of <score>` or `the text of <note>`."""
    var pending: List[Int] = [index]
    while len(pending) > 0:
        ref node = nodes[pending.pop()]
        for i in range(len(node.attribute_names)):
            if _holds_forbidden(node.attribute_values[i]):
                return _attribute_of(node.attribute_names[i], node.name)
        for child in node.children:
            if _holds_forbidden(nodes[child].text):
                return String("the text of <", node.name, ">")
        for child in _reversed_children(node):
            if not nodes[child].is_text():
                pending.append(child)
    return None


def _write_escaped[W: Writer](mut writer: W, text: String, attribute: Bool):
    """Write text with what XML reserves escaped: `&`, `<`, and `>`, and in
    an attribute also `"` and the line breaks and tabs a parser would read
    as spaces. A carriage return is escaped everywhere, as a parser would
    read it as a line break. A character XML forbids is written as U+FFFD,
    the replacement character: `save` refuses one before it gets here."""
    var out = List[UInt8](capacity=text.byte_length())
    var bytes = text.as_bytes()
    var next = 0
    while next < len(bytes):
        var forbidden = _forbidden_length(bytes, next)
        if forbidden > 0:
            _append_utf8(out, 0xFFFD)
            next += forbidden
            continue
        var byte = bytes[next]
        next += 1
        if byte == UInt8(ord("&")):
            out.extend("&amp;".as_bytes())
        elif byte == UInt8(ord("<")):
            out.extend("&lt;".as_bytes())
        elif byte == UInt8(ord(">")):
            out.extend("&gt;".as_bytes())
        elif byte == UInt8(ord("\r")):
            out.extend("&#13;".as_bytes())
        elif attribute and byte == UInt8(ord('"')):
            out.extend("&quot;".as_bytes())
        elif attribute and byte == UInt8(ord("\n")):
            out.extend("&#10;".as_bytes())
        elif attribute and byte == UInt8(ord("\t")):
            out.extend("&#9;".as_bytes())
        else:
            out.append(byte)
    writer.write(String(unsafe_from_utf8=out))
