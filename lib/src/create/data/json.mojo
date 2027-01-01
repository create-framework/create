from std.math import isinf, isnan
from std.memory import ArcPointer
from std.reflection import call_location

from create._native import Slot, address, check, entry, layout_of
from create._path import _caller_relative, _read_text_file, _write_text_file
from create._stop import _stop

from ._text import _fits_int, _is_whole, _place, _widen


comptime _ReadJSON = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_json_load` and `create_json_parse`: the address of the resolved
path or of the text, of the `Optional[JSON]` to read into, the program's
`_JSON_LAYOUT`, and the address of the error `String`; `False`,
having written the error, if the file can't be read, the text doesn't
parse, or the layouts differ."""

comptime _SaveJSON = def(Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_json_save`: the `JSON`'s address, the resolved path's, the
indent, the program's `_JSON_LAYOUT`, and the address of the error
`String`; `False`, having written the error, if the value can't be
written or the layouts differ."""

comptime _JSON_LAYOUT = layout_of[JSON, _Document, _Node]()
"""The sizes of `JSON` and of the document and nodes it shares, as one number:
the program passes it to the library, which refuses a value laid out differently
from its own."""


struct _JSONKind(Equatable, ImplicitlyCopyable, Movable):
    """Which of JSON's six kinds of value a node holds."""

    var value: Int

    comptime NULL = _JSONKind(0)
    comptime BOOL = _JSONKind(1)
    comptime NUMBER = _JSONKind(2)
    comptime STRING = _JSONKind(3)
    comptime ARRAY = _JSONKind(4)
    comptime OBJECT = _JSONKind(5)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: _JSONKind) -> Bool:
        return self.value == other.value

    def name(self) -> String:
        """The kind as a sentence names it: "a number", "an object"."""
        if self == _JSONKind.NULL:
            return "null"
        if self == _JSONKind.BOOL:
            return "a bool"
        if self == _JSONKind.NUMBER:
            return "a number"
        if self == _JSONKind.STRING:
            return "a string"
        if self == _JSONKind.ARRAY:
            return "an array"
        return "an object"


@fieldwise_init
struct _Node(Copyable, Movable):
    """One value in a document. Children are indices into the same document.

    A number keeps `integer` exact when it was written without a fraction
    or exponent and fits an `Int`; `number` always holds it as a float.
    `flag` is a bool's value; `text` a string's.
    """

    var kind: _JSONKind
    var flag: Bool
    var number: Float64
    var integer: Int
    var integral: Bool
    var text: String
    var keys: List[String]
    var children: List[Int]

    @staticmethod
    def scalar(kind: _JSONKind) -> _Node:
        return _Node(kind, False, 0.0, 0, False, "", [], [])


struct _Document(Movable):
    """Every node of one JSON document, in one list.

    One list rather than values nested in values, so a document is few
    allocations and a `JSON` can point at any value in it by index: a
    value's children are indices into this list. The document's outermost
    value is always node 0.
    """

    var nodes: List[_Node]
    var source: String
    """The file the document was loaded from, `<input>` for one parsed from
    text, or empty for one the program built."""

    def __init__(out self, var nodes: List[_Node], var source: String = ""):
        self.nodes = nodes^
        self.source = source^


struct JSON(Copyable, ImplicitlyCopyable, Movable, Sized, Writable):
    """A JSON value: an object, array, string, number, bool, or null.

    Loaded or parsed, a document is read through `[]` by key or index, and
    each step hands back a handle into the same document, so reading a
    nested value copies nothing:

    ```mojo
    var config = JSON.load("config.json")
    var speed = config["player"]["speed"].float()
    for enemy in config["enemies"].values():
        canvas.text(enemy["name"].string(), (0, y))
    ```

    A handle edits the document it points into, nested assignment and
    loops included, so a value read from a document **aliases** it, as in
    Processing, JavaScript, and Python. Copying a handle, or a list of them,
    copies the handle, not the value. `detach()` gives an independent one:

    ```mojo
    config["player"]["speed"] = 3.0
    for enemy in config["enemies"].values():
        enemy["hp"] = enemy["hp"].int() - 1
    var player = config["player"]          # still part of config
    var snapshot = config.detach()         # a document of its own
    ```

    A document built from nothing is written out as it will be saved, wherever
    a `JSON` is asked for:

    ```mojo
    var save: JSON = {"level": 3, "player": {"x": 120.5, "y": -40}}
    save["inventory"] = ["sword", "rope"]
    ```

    Assigning a value copies it in, so a value set under two keys is two
    values. Replacing a value leaves the old one in the document, unread,
    until `detach()` drops it: a document rewritten every frame for a long
    run stays small with `doc = doc.detach()` now and then. Prints as
    compact JSON text.

    Reading a value that is missing or of another kind raises an error that
    says where in the document it is, such as `["enemies"][1]["hp"]`, and
    names the file.
    """

    var _document: ArcPointer[_Document]
    var _index: Int

    def __init__(out self, *, _document: ArcPointer[_Document], _index: Int):
        self._document = _document
        self._index = _index

    def __init__(out self, *, var _node: _Node):
        self._document = ArcPointer(_Document([_node^]))
        self._index = 0

    @implicit
    def __init__(out self, value: Float64):
        """A number."""
        var node = _Node.scalar(_JSONKind.NUMBER)
        node.number = value
        self = JSON(_node=node^)

    @implicit
    def __init__(out self, value: FloatLiteral):
        """A number written out, such as `1.5`."""
        self = JSON(Float64(value))

    @implicit
    def __init__(out self, value: Float32):
        """A number, kept with the digits a `Float32` prints: `0.1` rather
        than `0.10000000149011612`."""
        self = JSON(_widen(value))

    @implicit
    def __init__(out self, value: IntLiteral):
        """A whole number written out, such as `12`."""
        self = JSON(Int(value))

    @implicit
    def __init__(out self, value: UInt8):
        """A whole number from 0 to 255, such as a colour's channel."""
        self = JSON(Int(value))

    @implicit
    def __init__(out self, value: Int):
        """A whole number, kept exact."""
        var node = _Node.scalar(_JSONKind.NUMBER)
        node.number = Float64(value)
        node.integer = value
        node.integral = True
        self = JSON(_node=node^)

    @implicit
    def __init__(out self, value: String):
        """A string."""
        var node = _Node.scalar(_JSONKind.STRING)
        node.text = value
        self = JSON(_node=node^)

    @implicit
    def __init__(out self, value: Bool):
        """A bool."""
        var node = _Node.scalar(_JSONKind.BOOL)
        node.flag = value
        self = JSON(_node=node^)

    def __init__(out self, var *values: JSON, __list_literal__: NoneType):
        """An array written out, such as `["sword", 3, True]`, its items of
        any kind."""
        self = JSON.array()
        for value in values:
            self._add(value)

    def __init__(
        out self,
        var keys: List[String],
        var values: List[JSON],
        __dict_literal__: NoneType,
    ):
        """An object written out, such as `{"name": "Ada", "level": 3}`, its
        values of any kind, objects and arrays included. Of a repeated key,
        the last value is kept."""
        self = JSON.object()
        for i in range(len(keys)):
            self._put(keys[i], values[i])

    def __init__(out self, *, copy: Self):
        """Another handle to the same value in the same document."""
        self._document = copy._document
        self._index = copy._index

    def detach(self) -> JSON:
        """A copy of this value as a document of its own, which changes
        apart from this one. Only what the value holds is copied, so the
        values an edit replaced are left behind."""
        var nodes = List[_Node]()
        _ = _extract(self._document[].nodes, self._index, nodes)
        # A value from inside the document has another path in its own, which
        # wouldn't lead to it in the file.
        var source = self._document[].source if self._index == 0 else String()
        return JSON(_document=ArcPointer(_Document(nodes^, source^)), _index=0)

    @staticmethod
    def object() -> JSON:
        """An empty object, `{}`, to fill with `json[key] = value`."""
        return JSON(_node=_Node.scalar(_JSONKind.OBJECT))

    @staticmethod
    def array() -> JSON:
        """An empty array, `[]`, to fill with `append`."""
        return JSON(_node=_Node.scalar(_JSONKind.ARRAY))

    @staticmethod
    def null() -> JSON:
        """`null`."""
        return JSON(_node=_Node.scalar(_JSONKind.NULL))

    @staticmethod
    @always_inline
    def load(path: String) raises -> JSON:
        """Load a JSON file. Syntax errors end with `path:line:column`.

        A relative `path` is resolved against the directory of the calling
        source file, not the working directory, as `Image.load`'s is.
        """
        # The path is resolved here, where the program's line is known; the
        # library reads and parses the file, which a program would
        # otherwise compile.
        var resolved = _caller_relative(path)
        var json = Slot(Optional[JSON]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadJSON, "create_json_load"]()(
                address(resolved),
                json.address(),
                _JSON_LAYOUT,
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("JSON.load: ", e)
        var loaded = json^.take()
        return loaded.take()

    @staticmethod
    def _load(path: String) raises -> JSON:
        """`load`, from a path already resolved: the library's half."""
        return _parse(_read_text_file(path), path)

    @staticmethod
    def _parse_here(text: String) raises -> JSON:
        """`parse`, without the call's subject: the library's half."""
        return _parse(text, "<input>")

    @staticmethod
    @always_inline
    def parse(text: String) raises -> JSON:
        """Parse JSON text already in memory."""
        var json = Slot(Optional[JSON]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadJSON, "create_json_parse"]()(
                address(text),
                json.address(),
                _JSON_LAYOUT,
                error.address(),
            )
            check(ok, error^)
        except e:
            raise Error("JSON.parse: ", e)
        var parsed = json^.take()
        return parsed.take()

    def is_object(self) -> Bool:
        """Whether this is an object."""
        return self._node().kind == _JSONKind.OBJECT

    def is_array(self) -> Bool:
        """Whether this is an array."""
        return self._node().kind == _JSONKind.ARRAY

    def is_string(self) -> Bool:
        """Whether this is a string."""
        return self._node().kind == _JSONKind.STRING

    def is_number(self) -> Bool:
        """Whether this is a number, whole or not."""
        return self._node().kind == _JSONKind.NUMBER

    def is_bool(self) -> Bool:
        """Whether this is a bool."""
        return self._node().kind == _JSONKind.BOOL

    def is_null(self) -> Bool:
        """Whether this is `null`."""
        return self._node().kind == _JSONKind.NULL

    def __len__(self) -> Int:
        """The number of an object's keys or an array's items; 0 otherwise."""
        return len(self._node().children)

    def __contains__(self, key: String) -> Bool:
        """Whether this is an object with `key`."""
        return key in self._node().keys

    def __getitem__(self, key: String) raises -> JSON:
        """The value under `key` in an object; raises if there is none."""
        ref node = self._expect(_JSONKind.OBJECT, "JSON.__getitem__")
        for i in range(len(node.keys)):
            if node.keys[i] == key:
                return self._at(node.children[i])
        raise Error(
            'JSON.__getitem__: no key "', key, '"', self._at_path(), self._in()
        )

    def __getitem__(self, index: Int) raises -> JSON:
        """Item `index` of an array, from 0; raises if out of range."""
        ref node = self._expect(_JSONKind.ARRAY, "JSON.__getitem__")
        self._check_index("JSON.__getitem__", index, len(node.children))
        return self._at(node.children[index])

    def __setitem__(self, key: String, value: JSON) raises:
        """Set `key` in an object to a copy of `value`, adding the key last
        if it is new."""
        _ = self._expect(_JSONKind.OBJECT, "JSON.__setitem__")
        self._put(key, value)

    def _put(self, key: String, value: JSON):
        """`__setitem__`, on what is known to be an object."""
        ref node = self._node()
        var slot = -1
        for i in range(len(node.keys)):
            if node.keys[i] == key:
                slot = i
        if slot >= 0 and self._is_node(value, node.children[slot]):
            return  # the write-back of a nested assignment
        var child = self._graft(value)
        ref target = self._node()  # the graft may have moved the nodes
        if slot >= 0:
            target.children[slot] = child
        else:
            target.keys.append(key)
            target.children.append(child)

    def __setitem__(self, index: Int, value: JSON) raises:
        """Set item `index` of an array to a copy of `value`."""
        ref node = self._expect(_JSONKind.ARRAY, "JSON.__setitem__")
        self._check_index("JSON.__setitem__", index, len(node.children))
        if self._is_node(value, node.children[index]):
            return  # the write-back of a nested assignment
        var child = self._graft(value)
        self._node().children[index] = child

    def get(self, key: String, default: JSON) raises -> JSON:
        """The value under `key` in an object, or `default` if it has none.

        Either way the result is a handle, as every copy of a `JSON` is:
        changing it changes the document the value is in, or `default`
        itself. Call `detach()` on it for a document of its own."""
        ref node = self._expect(_JSONKind.OBJECT, "JSON.get")
        for i in range(len(node.keys)):
            if node.keys[i] == key:
                return self._at(node.children[i])
        return default

    def append(self, value: JSON) raises:
        """Add a copy of `value` to the end of an array."""
        _ = self._expect(_JSONKind.ARRAY, "JSON.append")
        self._add(value)

    def _add(self, value: JSON):
        """`append`, to what is known to be an array."""
        var child = self._graft(value)
        self._node().children.append(child)

    def remove(self, key: String) raises:
        """Remove `key` from an object; raises if it has none."""
        ref node = self._expect(_JSONKind.OBJECT, "JSON.remove")
        for i in range(len(node.keys)):
            if node.keys[i] == key:
                _ = node.keys.pop(i)
                _ = node.children.pop(i)
                return
        raise Error(
            'JSON.remove: no key "', key, '"', self._at_path(), self._in()
        )

    def remove(self, index: Int) raises:
        """Remove item `index` from an array; later items move up by one."""
        ref node = self._expect(_JSONKind.ARRAY, "JSON.remove")
        self._check_index("JSON.remove", index, len(node.children))
        _ = node.children.pop(index)

    def keys(self) raises -> List[String]:
        """An object's keys, in the order the document has them."""
        return self._expect(_JSONKind.OBJECT, "JSON.keys").keys.copy()

    def values(self) raises -> List[JSON]:
        """An array's items, or an object's values, in order.

        Each is a handle into this document, like `[]`'s.
        """
        ref node = self._node()
        if node.kind != _JSONKind.ARRAY and node.kind != _JSONKind.OBJECT:
            raise Error(
                "JSON.values: expected an array or an object",
                self._at_path(),
                ", got ",
                node.kind.name(),
                self._in(),
            )
        var values = List[JSON](capacity=len(node.children))
        for child in node.children:
            values.append(self._at(child))
        return values^

    def items(self) raises -> List[Tuple[String, JSON]]:
        """An object's keys, each with its value, in the order the document
        has them, as Python's `dict.items()`:
        `for name, value in doc.items()`.

        Each value is a handle into this document, like `[]`'s.
        """
        ref node = self._expect(_JSONKind.OBJECT, "JSON.items")
        var items = List[Tuple[String, JSON]](capacity=len(node.children))
        for i in range(len(node.children)):
            items.append((node.keys[i], self._at(node.children[i])))
        return items^

    def float(self) raises -> Float64:
        """A number, as a float."""
        return self._expect(_JSONKind.NUMBER, "JSON.float").number

    def int(self) raises -> Int:
        """A whole number. Raises for one with a fraction, like `1.5`.

        A number written without a fraction or exponent is read exactly,
        all 64 bits; `3.0` and `3e2` are whole too.
        """
        ref node = self._expect(_JSONKind.NUMBER, "JSON.int")
        if node.integral:
            return node.integer
        var number = node.number
        if not _is_whole(number):
            raise Error(
                "JSON.int: expected a whole number",
                self._at_path(),
                ", got ",
                number,
                self._in(),
            )
        if not _fits_int(number):
            raise Error(
                "JSON.int: the number",
                self._at_path(),
                " must fit in an Int, got ",
                number,
                self._in(),
            )
        return Int(number)

    def string(self) raises -> String:
        """A string's text."""
        return self._expect(_JSONKind.STRING, "JSON.string").text

    def bool(self) raises -> Bool:
        """A bool's value."""
        return self._expect(_JSONKind.BOOL, "JSON.bool").flag

    def write_to[W: Writer](self, mut writer: W):
        _write_value(writer, self._document[].nodes, self._index)

    @always_inline
    def format(self, *, indent: Int = 2) -> String:
        """The value as JSON text, indented `indent` spaces a level, one item
        per line, as `save` writes it; 0 gives it compact, as it prints.

        An infinite or NaN number is written as `null`. A negative `indent`
        stops the program.
        """
        if indent < 0:
            _stop(
                "JSON.format",
                String("indent must be 0 or more, got ", indent),
                call_location(),
            )
        return self._format(indent)

    def _format(self, indent: Int) -> String:
        var text = String()
        _write_value(text, self._document[].nodes, self._index, indent)
        return text^

    def _node(self) -> ref[self._document[].nodes[0]] _Node:
        return self._document[].nodes[self._index]

    @always_inline
    def save(self, path: String, *, indent: Int = 2) raises:
        """Write the value to a JSON file, keys in their order.

        Indented `indent` spaces a level, one item per line; 0 writes it
        compact, as it prints. A negative `indent` stops the program.
        Raises for an infinite or NaN number, which JSON has no way to write.
        A relative `path` is resolved against the directory of the calling
        source file, as `load`'s is.
        """
        if indent < 0:
            _stop(
                "JSON.save",
                String("indent must be 0 or more, got ", indent),
                call_location(),
            )
        var resolved = _caller_relative(path)
        var error = Slot(String())
        try:
            var ok = entry[_SaveJSON, "create_json_save"]()(
                address(self),
                address(resolved),
                indent,
                _JSON_LAYOUT,
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("JSON.save: ", e)

    def _save(self, path: String, indent: Int) raises:
        """`save`, to a path already resolved."""
        ref nodes = self._document[].nodes
        if case .some(bad) = _non_finite(nodes, self._index):
            var at = _path_to(nodes, self._index, bad)
            raise Error(
                at if at else "the value",
                " must be a finite number: ",
                path,
            )
        _write_text_file(path, self._format(indent) + "\n")

    def _is_node(self, value: JSON, index: Int) -> Bool:
        """Whether `value` is the node at `index` of this document."""
        return value._document is self._document and value._index == index

    def _graft(self, value: JSON) -> Int:
        """Copy `value`'s subtree onto the end of this document; return the
        index of its root.

        Extracted first, so a value from this same document is read whole
        before the list it lives in grows.
        """
        var subtree = List[_Node]()
        _ = _extract(value._document[].nodes, value._index, subtree)
        ref nodes = self._document[].nodes
        var offset = len(nodes)
        for ref node in subtree:
            for ref child in node.children:
                child += offset
        nodes.extend(subtree^)
        return offset

    def _at(self, index: Int) -> JSON:
        return JSON(_document=self._document, _index=index)

    def _expect(
        self, kind: _JSONKind, subject: StaticString
    ) raises -> ref[self._document[].nodes[0]] _Node:
        ref node = self._node()
        if node.kind != kind:
            raise Error(
                subject,
                ": expected ",
                kind.name(),
                self._at_path(),
                ", got ",
                node.kind.name(),
                self._in(),
            )
        return node

    def _check_index(
        self, subject: StaticString, index: Int, count: Int
    ) raises:
        if index < 0 or index >= count:
            raise Error(
                subject,
                ": array index",
                self._at_path(),
                " must be 0 or more and less than ",
                count,
                ", got ",
                index,
                self._in(),
            )

    def _at_path(self) -> String:
        """Where the value is in its document, for an error message: ` at
        ["enemies"][1]`, or nothing for the document itself."""
        var path = _path_to(self._document[].nodes, 0, self._index)
        return String(" at ", path) if path else String()

    def _in(self) -> String:
        """The file the document was loaded from, to end an error message."""
        return _place(self._document[].source)


comptime _MAX_DEPTH = 512
"""Deepest nesting `parse` takes, so hostile input raises, not overflows."""


struct _Parser:
    var bytes: List[UInt8]
    var position: Int
    var source: String
    var nodes: List[_Node]

    def __init__(out self, text: String, source: String):
        self.bytes = List[UInt8](text.as_bytes())
        self.position = 0
        self.source = source
        self.nodes = []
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

    def skip_whitespace(mut self):
        while not self.at_end():
            var c = self.peek()
            if (
                c != UInt8(ord(" "))
                and c != UInt8(ord("\n"))
                and c != UInt8(ord("\r"))
                and c != UInt8(ord("\t"))
            ):
                return
            self.position += 1

    def expect_word(mut self, word: StaticString) raises:
        var expected = word.as_bytes()
        for i in range(len(expected)):
            if self.at_end() or self.peek() != expected[i]:
                raise self.fail("expected " + String(word))
            self.position += 1

    def value(mut self, depth: Int) raises -> Int:
        """Parse one value and its children; return its node's index."""
        self.skip_whitespace()
        if self.at_end():
            raise self.fail("expected a value, got end of input")
        var c = self.peek()
        if c == UInt8(ord("{")):
            return self.object(depth + 1)
        if c == UInt8(ord("[")):
            return self.array(depth + 1)
        if c == UInt8(ord('"')):
            var node = _Node.scalar(_JSONKind.STRING)
            node.text = self.string()
            return self.add(node^)
        if c == UInt8(ord("t")):
            self.expect_word("true")
            var node = _Node.scalar(_JSONKind.BOOL)
            node.flag = True
            return self.add(node^)
        if c == UInt8(ord("f")):
            self.expect_word("false")
            return self.add(_Node.scalar(_JSONKind.BOOL))
        if c == UInt8(ord("n")):
            self.expect_word("null")
            return self.add(_Node.scalar(_JSONKind.NULL))
        if c == UInt8(ord("-")) or (
            c >= UInt8(ord("0")) and c <= UInt8(ord("9"))
        ):
            return self.add(self.number())
        raise self.fail('expected a value, got "' + String(chr(Int(c))) + '"')

    def add(mut self, var node: _Node) -> Int:
        self.nodes.append(node^)
        return len(self.nodes) - 1

    def nest(self, depth: Int) raises:
        if depth > _MAX_DEPTH:
            raise self.fail(
                "nested deeper than " + String(_MAX_DEPTH) + " levels"
            )

    def object(mut self, depth: Int) raises -> Int:
        self.nest(depth)
        self.position += 1  # {
        var index = self.add(_Node.scalar(_JSONKind.OBJECT))
        var keys = List[String]()
        var children = List[Int]()
        self.skip_whitespace()
        if not self.at_end() and self.peek() == UInt8(ord("}")):
            self.position += 1
        else:
            while True:
                self.skip_whitespace()
                if self.at_end() or self.peek() != UInt8(ord('"')):
                    raise self.fail("expected a key in quotes")
                var key = self.string()
                self.skip_whitespace()
                if self.at_end() or self.peek() != UInt8(ord(":")):
                    raise self.fail('expected ":" after a key')
                self.position += 1
                var child = self.value(depth)
                var existing = -1
                for i in range(len(keys)):
                    if keys[i] == key:
                        existing = i
                if existing >= 0:
                    children[existing] = child  # the last of a repeated key
                else:
                    keys.append(key^)
                    children.append(child)
                self.skip_whitespace()
                if self.at_end():
                    raise self.fail("unterminated object")
                if self.peek() == UInt8(ord(",")):
                    self.position += 1
                    continue
                if self.peek() == UInt8(ord("}")):
                    self.position += 1
                    break
                raise self.fail('expected "," after a value')
        self.nodes[index].keys = keys^
        self.nodes[index].children = children^
        return index

    def array(mut self, depth: Int) raises -> Int:
        self.nest(depth)
        self.position += 1  # [
        var index = self.add(_Node.scalar(_JSONKind.ARRAY))
        var children = List[Int]()
        self.skip_whitespace()
        if not self.at_end() and self.peek() == UInt8(ord("]")):
            self.position += 1
        else:
            while True:
                children.append(self.value(depth))
                self.skip_whitespace()
                if self.at_end():
                    raise self.fail("unterminated array")
                if self.peek() == UInt8(ord(",")):
                    self.position += 1
                    continue
                if self.peek() == UInt8(ord("]")):
                    self.position += 1
                    break
                raise self.fail('expected "," after a value')
        self.nodes[index].children = children^
        return index

    def string(mut self) raises -> String:
        """Parse a quoted string, escapes decoded, to UTF-8."""
        var start = self.position
        self.position += 1  # "
        var out = List[UInt8]()
        while True:
            if self.at_end():
                self.position = start
                raise self.fail("unterminated string")
            var c = self.peek()
            if c == UInt8(ord('"')):
                self.position += 1
                return String(unsafe_from_utf8=out)
            if c < 0x20:
                raise self.fail("control character in a string")
            if c != UInt8(ord("\\")):
                out.append(c)
                self.position += 1
                continue
            self.position += 1
            if self.at_end():
                continue  # reported as unterminated above
            var escape = self.peek()
            self.position += 1
            if escape == UInt8(ord('"')):
                out.append(UInt8(ord('"')))
            elif escape == UInt8(ord("\\")):
                out.append(UInt8(ord("\\")))
            elif escape == UInt8(ord("/")):
                out.append(UInt8(ord("/")))
            elif escape == UInt8(ord("b")):
                out.append(0x08)
            elif escape == UInt8(ord("f")):
                out.append(0x0C)
            elif escape == UInt8(ord("n")):
                out.append(UInt8(ord("\n")))
            elif escape == UInt8(ord("r")):
                out.append(UInt8(ord("\r")))
            elif escape == UInt8(ord("t")):
                out.append(UInt8(ord("\t")))
            elif escape == UInt8(ord("u")):
                _append_utf8(out, self.codepoint())
            else:
                self.position -= 2
                raise self.fail("unknown escape")

    def codepoint(mut self) raises -> Int:
        """The codepoint of a `\\uXXXX` escape, joining a surrogate pair."""
        var high = self.hex4()
        if high >= 0xDC00 and high <= 0xDFFF:
            raise self.fail("unpaired low surrogate")
        if high < 0xD800 or high > 0xDBFF:
            return high
        if (
            self.position + 1 >= len(self.bytes)
            or self.bytes[self.position] != UInt8(ord("\\"))
            or self.bytes[self.position + 1] != UInt8(ord("u"))
        ):
            raise self.fail("unpaired high surrogate")
        self.position += 2
        var low = self.hex4()
        if low < 0xDC00 or low > 0xDFFF:
            raise self.fail("unpaired high surrogate")
        return 0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00)

    def hex4(mut self) raises -> Int:
        var result = 0
        for _ in range(4):
            if self.at_end():
                raise self.fail("expected four hex digits")
            var c = Int(self.peek())
            var digit: Int
            if c >= ord("0") and c <= ord("9"):
                digit = c - ord("0")
            elif c >= ord("a") and c <= ord("f"):
                digit = c - ord("a") + 10
            elif c >= ord("A") and c <= ord("F"):
                digit = c - ord("A") + 10
            else:
                raise self.fail("expected four hex digits")
            result = result * 16 + digit
            self.position += 1
        return result

    def number(mut self) raises -> _Node:
        """Parse a number as JSON's grammar has it, no `+`, no leading 0."""
        var start = self.position
        var integral = True
        if self.peek() == UInt8(ord("-")):
            self.position += 1
        if self.at_end() or not _is_digit(self.peek()):
            raise self.fail("expected a digit")
        if self.peek() == UInt8(ord("0")):
            self.position += 1
        else:
            self.digits()
        if not self.at_end() and self.peek() == UInt8(ord(".")):
            integral = False
            self.position += 1
            if self.at_end() or not _is_digit(self.peek()):
                raise self.fail('expected a digit after "."')
            self.digits()
        if not self.at_end() and (
            self.peek() == UInt8(ord("e")) or self.peek() == UInt8(ord("E"))
        ):
            integral = False
            self.position += 1
            if not self.at_end() and (
                self.peek() == UInt8(ord("+")) or self.peek() == UInt8(ord("-"))
            ):
                self.position += 1
            if self.at_end() or not _is_digit(self.peek()):
                raise self.fail("expected a digit in the exponent")
            self.digits()
        var text = String(
            unsafe_from_utf8=Span(self.bytes)[start : self.position]
        )
        var node = _Node.scalar(_JSONKind.NUMBER)
        try:
            node.number = _to_float(text)
        except:
            raise self.fail('cannot read the number, got "' + text + '"')
        if integral:
            try:
                node.integer = Int(text)
                node.integral = True
            except:
                pass  # beyond 64 bits: kept as a float
        return node^

    def digits(mut self):
        while not self.at_end() and _is_digit(self.peek()):
            self.position += 1


def _to_float(text: String) raises -> Float64:
    """A number's text as a float, however many digits it has.

    `atof` refuses a long mantissa, so past 19 significant digits the rest
    are dropped into the exponent: more than a float holds anyway.
    """
    try:
        return atof(text)
    except:
        pass
    var negative = text.startswith("-")
    var digits = String()
    var exponent = 0
    var in_fraction = False
    var parts = text.lower().split("e")
    if len(parts) == 2:
        exponent = Int(String(parts[1]))
    for byte in parts[0].as_bytes():
        if byte == UInt8(ord(".")):
            in_fraction = True
        elif _is_digit(byte):
            if digits.byte_length() == 0 and byte == UInt8(ord("0")):
                if in_fraction:
                    exponent -= 1
                continue
            if digits.byte_length() < 19:
                digits += String(chr(Int(byte)))
                if in_fraction:
                    exponent -= 1
            elif not in_fraction:
                exponent += 1
    if digits.byte_length() == 0:
        return -0.0 if negative else 0.0
    return atof(("-" if negative else "") + digits + "e" + String(exponent))


def _extract(nodes: List[_Node], index: Int, mut out: List[_Node]) -> Int:
    """Copy the subtree under `index` onto the end of `out`, children
    renumbered; return the index of its root there.

    Only what the subtree reaches is copied, so the nodes an edit left
    behind are dropped. A worklist rather than recursion, so a document
    nested by code, deeper than `parse` allows, copies too.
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


def _is_digit(c: UInt8) -> Bool:
    return c >= UInt8(ord("0")) and c <= UInt8(ord("9"))


def _append_utf8(mut out: List[UInt8], codepoint: Int):
    if codepoint < 0x80:
        out.append(UInt8(codepoint))
    elif codepoint < 0x800:
        out.append(UInt8(0xC0 | (codepoint >> 6)))
        out.append(UInt8(0x80 | (codepoint & 0x3F)))
    elif codepoint < 0x10000:
        out.append(UInt8(0xE0 | (codepoint >> 12)))
        out.append(UInt8(0x80 | ((codepoint >> 6) & 0x3F)))
        out.append(UInt8(0x80 | (codepoint & 0x3F)))
    else:
        out.append(UInt8(0xF0 | (codepoint >> 18)))
        out.append(UInt8(0x80 | ((codepoint >> 12) & 0x3F)))
        out.append(UInt8(0x80 | ((codepoint >> 6) & 0x3F)))
        out.append(UInt8(0x80 | (codepoint & 0x3F)))


def _parse(text: String, source: String) raises -> JSON:
    var parser = _Parser(text, source)
    var root = parser.value(0)
    parser.skip_whitespace()
    if not parser.at_end():
        raise parser.fail("unexpected text after the value")
    var nodes = List[_Node]()
    swap(nodes, parser.nodes)
    return JSON(_document=ArcPointer(_Document(nodes^, source)), _index=root)


def _write_value[
    W: Writer
](mut writer: W, nodes: List[_Node], index: Int, indent: Int = 0):
    """Write a value as JSON text: compact with `indent` 0, else one item
    per line, nested `indent` spaces a level.

    A number with no JSON form (infinite or NaN) is written as `null`. A
    stack of the arrays and objects being written, each with the child it
    writes next, takes the place of recursion, so a document nested by code,
    deeper than `parse` allows, writes too.
    """
    var containers = List[Int]()
    var next = List[Int]()
    if _write_start(writer, nodes[index]):
        containers.append(index)
        next.append(0)
    while len(containers) > 0:
        var top = len(containers) - 1
        ref node = nodes[containers[top]]
        var is_object = node.kind == _JSONKind.OBJECT
        var i = next[top]
        if i == len(node.children):
            _ = containers.pop()
            _ = next.pop()
            if i > 0:
                _write_break(writer, indent, len(containers))
            writer.write("}" if is_object else "]")
            continue
        next[top] = i + 1
        if i > 0:
            writer.write(",")
        _write_break(writer, indent, len(containers))
        if is_object:
            _write_string(writer, node.keys[i])
            writer.write(": " if indent > 0 else ":")
        var child = node.children[i]
        if _write_start(writer, nodes[child]):
            containers.append(child)
            next.append(0)


def _write_start[W: Writer](mut writer: W, node: _Node) -> Bool:
    """Write a scalar whole, or an array's or object's opening bracket;
    return whether it was an array or an object, whose items come next."""
    if node.kind == _JSONKind.NULL:
        writer.write("null")
    elif node.kind == _JSONKind.BOOL:
        writer.write("true" if node.flag else "false")
    elif node.kind == _JSONKind.NUMBER:
        if node.integral:
            writer.write(node.integer)
        elif isnan(node.number) or isinf(node.number):
            writer.write("null")
        else:
            writer.write(node.number)
    elif node.kind == _JSONKind.STRING:
        _write_string(writer, node.text)
    else:
        writer.write("{" if node.kind == _JSONKind.OBJECT else "[")
        return True
    return False


def _write_break[W: Writer](mut writer: W, indent: Int, depth: Int):
    """A line break and the indentation for `depth`, when indenting."""
    if indent > 0:
        writer.write("\n", " " * (indent * depth))


def _non_finite(nodes: List[_Node], index: Int) -> Optional[Int]:
    """The index of the first infinite or NaN number under `index`, if any.

    A worklist rather than recursion, as in `_extract`. Children go on in
    reverse, so they come off in order and the first such number is found.
    """
    var pending: List[Int] = [index]
    while len(pending) > 0:
        var at = pending.pop()
        ref node = nodes[at]
        if node.kind == _JSONKind.NUMBER:
            if not node.integral and (isnan(node.number) or isinf(node.number)):
                return at
            continue
        for i in reversed(range(len(node.children))):
            pending.append(node.children[i])
    return None


def _path_to(nodes: List[_Node], root: Int, index: Int) -> String:
    """How a program reaches `index` from `root`, such as `["enemies"][1]`;
    empty for `root` itself, and for a value no longer under it.

    A node doesn't keep its parent, so this searches for it at each step up:
    only an error asks for a path, and every other edit is spared keeping
    parents right.
    """
    var steps = List[String]()
    var at = index
    while at != root:
        var step = Optional[String]()
        for parent in range(len(nodes)):
            ref node = nodes[parent]
            for i in range(len(node.children)):
                if node.children[i] == at:
                    if node.kind == _JSONKind.OBJECT:
                        step = String('["', node.keys[i], '"]')
                    else:
                        step = String("[", i, "]")
                    break
            if step:
                at = parent
                break
        if not step:
            return ""
        steps.append(step.take())
    var path = String()
    for i in reversed(range(len(steps))):
        path += steps[i]
    return path^


def _write_string[W: Writer](mut writer: W, text: String):
    """Write `text` quoted, escaping what JSON requires."""
    comptime HEX = "0123456789abcdef"
    var hex = HEX.as_bytes()
    var out = List[UInt8](capacity=text.byte_length() + 2)
    out.append(UInt8(ord('"')))
    for byte in text.as_bytes():
        var escape: UInt8 = 0
        if byte == UInt8(ord('"')):
            escape = UInt8(ord('"'))
        elif byte == UInt8(ord("\\")):
            escape = UInt8(ord("\\"))
        elif byte == UInt8(ord("\n")):
            escape = UInt8(ord("n"))
        elif byte == UInt8(ord("\r")):
            escape = UInt8(ord("r"))
        elif byte == UInt8(ord("\t")):
            escape = UInt8(ord("t"))
        elif byte < 0x20:
            out.append(UInt8(ord("\\")))
            out.append(UInt8(ord("u")))
            out.append(UInt8(ord("0")))
            out.append(UInt8(ord("0")))
            out.append(hex[Int(byte >> 4)])
            out.append(hex[Int(byte & 0xF)])
            continue
        if escape != 0:
            out.append(UInt8(ord("\\")))
            out.append(escape)
        else:
            out.append(byte)
    out.append(UInt8(ord('"')))
    writer.write(String(unsafe_from_utf8=out))
