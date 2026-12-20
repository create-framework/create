"""Internal: the part of CSS an SVG's `<style>` element needs, as editors
write it: rules whose selectors are an element's name, its classes, its
`id`, `*`, or a compound of them (`path.st0`), such as Illustrator's
`.st0{fill:#e05d5d;}`.

A selector with a combinator (`g path`, `g > path`), an attribute
(`[fill]`), or a pseudo-class (`:hover`) is left out, and so is a rule with
no other selector. At-rules (`@media`, `@font-face`, `@import`) are left
out with their blocks.
"""

from create.data import XML


struct _Selector(Copyable, Movable):
    """A compound selector: an element's name (empty or `*` for any), an
    `id` (empty for any), and classes the element must all have."""

    var element: String
    var id: String
    var classes: List[String]

    def __init__(out self):
        self.element = ""
        self.id = ""
        self.classes = []

    def specificity(self) -> Int:
        """CSS's specificity, its three counts as one number: ids, then
        classes, then element names."""
        var names = 1 if (self.element != "" and self.element != "*") else 0
        var ids = 1 if self.id != "" else 0
        return ids * 1_000_000 + len(self.classes) * 1000 + names

    def matches(self, name: String, id: String, classes: List[String]) -> Bool:
        """Whether an element named `name` with `id` and `classes`
        matches."""
        if self.element != "" and self.element != "*" and self.element != name:
            return False
        if self.id != "" and self.id != id:
            return False
        for wanted in self.classes:
            var found = False
            for c in classes:
                if c == wanted:
                    found = True
                    break
            if not found:
                return False
        return True


struct _Declaration(Copyable, Movable):
    var name: String
    var value: String
    var important: Bool

    def __init__(
        out self, var name: String, var value: String, important: Bool
    ):
        self.name = name^
        self.value = value^
        self.important = important


struct _CSSRule(Copyable, Movable):
    var selectors: List[_Selector]
    var declarations: List[_Declaration]

    def __init__(
        out self,
        var selectors: List[_Selector],
        var declarations: List[_Declaration],
    ):
        self.selectors = selectors^
        self.declarations = declarations^


def _without_comments(text: String) -> String:
    """`text` with every `/* … */` taken out; an unclosed one runs to the
    end."""
    var out = String()
    var rest = text
    while True:
        var start = rest.find("/*")
        if start < 0:
            out += rest
            return out^
        out += String(rest[byte=:start])
        var end = rest.find("*/", start + 2)
        if end < 0:
            return out^
        var after = String(rest[byte = end + 2 :])
        rest = after^


def _is_name_byte(byte: UInt8) -> Bool:
    var c = Int(byte)
    return (
        (c >= ord("a") and c <= ord("z"))
        or (c >= ord("A") and c <= ord("Z"))
        or (c >= ord("0") and c <= ord("9"))
        or c == ord("-")
        or c == ord("_")
        or c >= 0x80
    )


def _parse_selector(text: String) -> Optional[_Selector]:
    """A compound selector, or `None` for one this reader doesn't match."""
    var bytes = text.as_bytes()
    var n = len(bytes)
    if n == 0:
        return None
    var selector = _Selector()
    var i = 0
    if bytes[0] == UInt8(ord("*")):
        selector.element = "*"
        i = 1
    else:
        while i < n and _is_name_byte(bytes[i]):
            i += 1
        selector.element = String(text[byte=:i])
    while i < n:
        var kind = bytes[i]
        if kind != UInt8(ord(".")) and kind != UInt8(ord("#")):
            return None  # a combinator, attribute, or pseudo-class
        var start = i + 1
        i = start
        while i < n and _is_name_byte(bytes[i]):
            i += 1
        if i == start:
            return None
        var name = String(text[byte=start:i])
        if kind == UInt8(ord(".")):
            selector.classes.append(name^)
        else:
            selector.id = name^
    return selector^


def _parse_declarations(text: String) -> List[_Declaration]:
    """A block's `name: value` declarations, names in lower case."""
    var declarations = List[_Declaration]()
    for piece in text.split(";"):
        var at = piece.find(":")
        if at < 0:
            continue
        var name = String(String(piece[byte=:at]).strip()).lower()
        var value = String(String(piece[byte = at + 1 :]).strip())
        var important = False
        var bang = value.find("!")
        if bang >= 0:
            var flag = String(String(value[byte = bang + 1 :]).strip()).lower()
            if flag == "important":
                important = True
            var bare = String(String(value[byte=:bang]).strip())
            value = bare^
        if name.byte_length() > 0 and value.byte_length() > 0:
            declarations.append(_Declaration(name^, value^, important))
    return declarations^


def _parse_stylesheet(text: String) -> List[_CSSRule]:
    """A style sheet's rules, in order."""
    var sheet = _without_comments(text)
    var rules = List[_CSSRule]()
    var bytes = sheet.as_bytes()
    var n = len(bytes)
    var i = 0
    while i < n:
        while i < n and (bytes[i] == UInt8(ord(" ")) or bytes[i] < 0x20):
            i += 1
        if i >= n:
            break
        if bytes[i] == UInt8(ord("@")):
            # An at-rule ends at its `;`, or with its block.
            while (
                i < n
                and bytes[i] != UInt8(ord(";"))
                and bytes[i] != UInt8(ord("{"))
            ):
                i += 1
            if i < n and bytes[i] == UInt8(ord("{")):
                i = _block_end(bytes, i)
            i += 1
            continue
        var open = i
        while open < n and bytes[open] != UInt8(ord("{")):
            open += 1
        if open >= n:
            break
        var close = _block_end(bytes, open)
        var selectors = List[_Selector]()
        for part in String(sheet[byte=i:open]).split(","):
            var selector = _parse_selector(String(String(part).strip()))
            if selector:
                selectors.append(selector.take())
        if len(selectors) > 0:
            var body = String(sheet[byte = open + 1 : min(close, n)])
            rules.append(_CSSRule(selectors^, _parse_declarations(body)))
        i = close + 1
    return rules^


def _block_end(bytes: Span[UInt8, _], open: Int) -> Int:
    """Where the block opened by the `{` at `open` closes, nested blocks
    and all; the end of the text if it doesn't."""
    var depth = 0
    var i = open
    while i < len(bytes):
        if bytes[i] == UInt8(ord("{")):
            depth += 1
        elif bytes[i] == UInt8(ord("}")):
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return len(bytes)


def _collect_stylesheets(element: XML, mut into: List[_CSSRule]) raises:
    """The rules of every `<style>` in or under `element`, in document
    order."""
    var name = element.name()
    var at = name.rfind(":")
    if at >= 0:
        var local = String(name[byte = at + 1 :])
        name = local^
    if name == "style":
        var kind = "text/css"
        if element.has_attribute("type"):
            kind = String(element.string("type").strip()).lower()
        if kind == "text/css" or kind == "":
            into.extend(_parse_stylesheet(element.text()))
        return
    for child in element.children():
        _collect_stylesheets(child, into)
