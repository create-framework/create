from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from create.files import source_path
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    entry,
    layout_of,
)
from create.data import XML
from create.data.xml import _ReadXML, _SaveXML
from std.os import makedirs

comptime FIXTURES = "../fixtures/data/"
comptime SCRATCH = "/tmp/create_test_xml/"


def _scratch(name: String) raises -> String:
    makedirs(SCRATCH, exist_ok=True)
    return SCRATCH + name


def _read(path: String) raises -> String:
    with open(path, "r") as f:
        return f.read()


def _names(elements: List[XML]) -> List[String]:
    var names = List[String]()
    for element in elements:
        names.append(element.name())
    return names^


def test_reads_attributes_and_children() raises -> None:
    var map = XML.load(FIXTURES + "map.tmx")
    assert_equal(map.name(), "map")
    assert_equal(map.int("width"), 20)
    assert_equal(map.float("version"), 1.1)
    assert_false(map.bool("infinite"))
    assert_equal(map.string("height"), "15")
    var layers = map.children("layer")
    assert_equal(len(layers), 2)
    assert_true(layers[0].bool("visible"))
    assert_equal(layers[1].string("name"), "trees & rocks")
    assert_equal(layers[1].float("opacity"), 0.5)
    assert_equal(layers[0].child("data").text(), "1,2,3")
    assert_equal(map.child("objectgroup").child("object").int("y"), 48)


def test_attributes_and_children_keep_document_order() raises -> None:
    var map = XML.load(FIXTURES + "map.tmx")
    assert_equal(map.attributes(), ["version", "width", "height", "infinite"])
    assert_equal(
        _names(map.children()), ["tileset", "layer", "layer", "objectgroup"]
    )
    assert_true(map.has_attribute("width"))
    assert_false(map.has_attribute("depth"))
    assert_true(map.has_child("tileset"))
    assert_false(map.has_child("data"))


def test_find_all_reaches_every_depth_in_order() raises -> None:
    var doc = XML.parse("<a><b id='1'><b id='2'/></b><c><b id='3'/></c></a>")
    var found = doc.find_all("b")
    assert_equal(len(found), 3)
    for i in range(3):
        assert_equal(found[i].int("id"), i + 1)
    assert_equal(len(found[0].find_all("b")), 1)  # not itself
    assert_equal(len(doc.find_all("a")), 0)


def test_missing_and_malformed_values_raise_naming_them() raises -> None:
    var map = XML.load(FIXTURES + "map.tmx")
    with assert_raises(contains='XML.int: no attribute "depth"'):
        _ = map.int("depth")
    with assert_raises(contains='XML.string: no attribute "depth"'):
        _ = map.string("depth")
    with assert_raises(
        contains=(
            'XML.int: attribute "version" of <map> must hold a whole number,'
            ' got "1.10"'
        )
    ):
        _ = map.int("version")
    with assert_raises(
        contains=(
            'XML.bool: attribute "width" of <map> must hold true or false, got'
            ' "20"'
        )
    ):
        _ = map.bool("width")
    with assert_raises(
        contains=(
            'XML.float: attribute "x" of <a> must hold a number, got "left"'
        )
    ):
        _ = XML.parse('<a x="left"/>').float("x")
    with assert_raises(contains='XML.child: no child element "data"'):
        _ = map.child("data")
    with assert_raises(contains='XML.remove_attribute: no attribute "depth"'):
        map.remove_attribute("depth")


def test_text_joins_the_text_inside_in_order() raises -> None:
    var p = XML.parse("<p>Some <b>bold</b> and <i>slanted</i> words</p>")
    assert_equal(p.text(), "Some bold and slanted words")
    assert_equal(p.child("b").text(), "bold")
    assert_equal(len(p.children()), 2)
    assert_equal(XML.parse("<a/>").text(), "")


def test_entities_cdata_and_comments_in_text() raises -> None:
    var doc = XML.parse(
        "<a>&lt;&gt;&amp;&quot;&apos; &#233;&#x1F600;"
        "<!-- hidden --><![CDATA[<raw> & ]]>end</a>"
    )
    assert_equal(doc.text(), "<>&\"' é😀<raw> & end")


def test_a_doctype_is_skipped_whole() raises -> None:
    var doc = XML.parse(
        "<!DOCTYPE map SYSTEM 'map.dtd' [ <!-- don't ] --> <?pi it's ?>"
        " <!ENTITY e \"]>\"> ]><map name='x'/>"
    )
    assert_equal(doc.name(), "map")
    assert_equal(doc.string("name"), "x")


def test_line_breaks_are_normalised() raises -> None:
    var doc = XML.parse('<a v="x\r\ny\tz">one\r\ntwo\rthree</a>')
    assert_equal(doc.string("v"), "x y z")
    assert_equal(doc.text(), "one\ntwo\nthree")


def test_indentation_is_dropped_but_spaces_in_text_are_kept() raises -> None:
    var data = XML.parse("<list>\n  <item/>\n  <item/>\n</list>")
    assert_equal(String(data), "<list><item/><item/></list>")
    var mixed = XML.parse("<p><b>a</b> <i>b</i></p>")
    assert_equal(mixed.text(), "a b")
    assert_equal(String(mixed), "<p><b>a</b> <i>b</i></p>")
    assert_equal(XML.parse("<a>  </a>").text(), "  ")
    var lines = XML.parse("<p><b>a</b>\n  <i>b</i></p>")
    assert_equal(lines.text(), "ab")  # a line break between them is layout


def test_names_keep_their_namespace_prefix() raises -> None:
    var svg = XML.parse(
        '<svg xmlns="http://www.w3.org/2000/svg"'
        ' xmlns:xlink="http://www.w3.org/1999/xlink">'
        '<svg:use xlink:href="#dot"/></svg>'
    )
    assert_equal(svg.string("xmlns"), "http://www.w3.org/2000/svg")
    assert_equal(svg.child("svg:use").string("xlink:href"), "#dot")


def test_building_a_document() raises -> None:
    var doc = XML("scores")
    var entry = doc.append("score")
    entry.set("name", "Ada")
    entry.set("points", 1200)
    entry.set("ratio", 0.5)
    entry.set("best", True)
    entry.set("name", "Grace")  # replaces it where it is
    doc.append("note").set_text("a < b & c")
    assert_equal(
        String(doc),
        (
            '<scores><score name="Grace" points="1200" ratio="0.5"'
            ' best="true"/><note>a &lt; b &amp; c</note></scores>'
        ),
    )
    assert_equal(doc.child("score").int("points"), 1200)


def test_a_handle_edits_its_document() raises -> None:
    var map = XML.load(FIXTURES + "map.tmx")
    for layer in map.children("layer"):
        layer.set("visible", False)
    map.child("layer").child("data").set_text("9,9,9")
    var layers = map.children("layer")
    assert_false(layers[0].bool("visible"))
    assert_false(layers[1].bool("visible"))
    assert_equal(layers[0].child("data").text(), "9,9,9")
    var copy = map.detach()
    copy.set("width", 99)
    assert_equal(map.int("width"), 20)
    assert_equal(copy.int("width"), 99)


def test_append_copies_an_element_and_its_contents() raises -> None:
    var row = XML("row")
    row.append("cell").set_text("1")
    var table = XML("table")
    table.append(row)
    table.append(row)
    table.child("row").child("cell").set_text("2")
    assert_equal(row.child("cell").text(), "1")  # the original is unchanged
    assert_equal(
        String(table),
        "<table><row><cell>2</cell></row><row><cell>1</cell></row></table>",
    )
    table.append(table)  # a copy of itself, as it was
    assert_equal(len(table.children()), 3)
    assert_equal(len(table.children()[2].children()), 2)


def test_set_text_replaces_the_children_and_append_text_adds() raises -> None:
    var p = XML.parse("<p><b>x</b></p>")
    p.set_text("plain")
    assert_equal(String(p), "<p>plain</p>")
    p.append("b").set_text("bold")
    p.append_text("!")
    assert_equal(String(p), "<p>plain<b>bold</b>!</p>")
    assert_equal(p.text(), "plainbold!")
    p.set_text("")
    assert_equal(String(p), "<p/>")


def test_remove_and_remove_attribute() raises -> None:
    var map = XML.load(FIXTURES + "map.tmx")
    map.remove(map.children("layer")[0])
    assert_equal(_names(map.children()), ["tileset", "layer", "objectgroup"])
    assert_equal(map.child("layer").string("name"), "trees & rocks")
    map.remove_attribute("version")
    assert_equal(map.attributes(), ["width", "height", "infinite"])


def test_save_indents_elements_and_keeps_text_on_its_line() raises -> None:
    var doc = XML.parse(
        '<scores><score name="Ada"><note>first <b>try</b></note></score>'
        '<score name="x&quot;y&#10;z"/></scores>'
    )
    var path = _scratch("scores.xml")
    doc.save(path)
    assert_equal(
        _read(path),
        (
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            "<scores>\n"
            '  <score name="Ada">\n'
            "    <note>first <b>try</b></note>\n"
            "  </score>\n"
            '  <score name="x&quot;y&#10;z"/>\n'
            "</scores>\n"
        ),
    )
    assert_equal(String(XML.load(path)), String(doc))
    doc.save(path, indent=0)
    assert_equal(
        _read(path),
        '<?xml version="1.0" encoding="UTF-8"?>\n' + String(doc) + "\n",
    )


def test_a_saved_file_loads_back_the_same() raises -> None:
    var map = XML.load(FIXTURES + "map.tmx")
    var path = _scratch("map.tmx")
    map.save(path, indent=4)
    assert_equal(String(XML.load(path)), String(map))


def test_deep_nesting_parses_prints_and_copies() raises -> None:
    var text = String()
    for _ in range(2000):
        text += "<a>"
    for _ in range(2000):
        text += "</a>"
    var doc = XML.parse(text)
    assert_equal(String(doc.detach()), text.replace("<a></a>", "<a/>"))


def test_malformed_input_names_line_and_column() raises -> None:
    var path = source_path(FIXTURES + "bad_tag.xml")
    with assert_raises(
        contains=String(
            'XML.load: expected "</layer>", got "</map>": ', path, ":3:5"
        )
    ):
        _ = XML.load(FIXTURES + "bad_tag.xml")
    var cases: List[Tuple[String, String]] = [
        ("", "expected the root element: <input>:1:1"),
        ("<a>", "unterminated element <a>: <input>:1:4"),
        ("<a></a><b/>", "unexpected text after the root element: <input>:1:8"),
        ("<a x='1' x='2'/>", 'repeated attribute "x": <input>:1:10'),
        ("<a x=1/>", "expected a value in quotes: <input>:1:6"),
        ("<a x='1'y='2'/>", 'expected a space, ">", or "/>": <input>:1:9'),
        ("<a>&nbsp;</a>", 'unknown entity "&nbsp;": <input>:1:4'),
        ("<a>AT&T</a>", '"&" must be written "&amp;": <input>:1:6'),
        ("<a>&#0;</a>", "character reference to no character: <input>:1:4"),
        ("<a>&#xZZ;</a>", "expected digits in a character reference"),
        ("<a x='<'/>", '"<" must be written "&lt;" in a value: <input>:1:7'),
        ("<a><!-- open</a>", "unterminated comment: <input>:1:4"),
        ("<a><![CDATA[x</a>", "unterminated CDATA section: <input>:1:4"),
        ("<1a/>", "expected a name: <input>:1:2"),
    ]
    for bad in cases:
        with assert_raises(contains=String("XML.parse: ", bad[1])):
            _ = XML.parse(bad[0])


def test_load_of_a_missing_file_raises() raises -> None:
    with assert_raises(contains="XML.load: cannot open the file"):
        _ = XML.load(SCRATCH + "missing.xml")


def test_a_parse_from_another_layout_is_refused() raises -> None:
    var text = String("<a/>")
    var xml = Slot(Optional[XML]())
    var error = Slot(String())
    var ok = entry[_ReadXML, "create_xml_parse"]()(
        address(text), xml.address(), layout_of[XML]() + 1, error.address()
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    assert_false(Bool(xml^.take()))
    _ = text^


def test_a_save_from_another_layout_is_refused() raises -> None:
    var value = XML("a")
    var path = String("/nonexistent/a.xml")
    var error = Slot(String())
    var ok = entry[_SaveXML, "create_xml_save"]()(
        address(value),
        address(path),
        2,
        layout_of[XML]() + 1,
        error.address(),
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    _ = value^
    _ = path^


def test_an_empty_name_matches_no_text() raises -> None:
    var p = XML.parse("<p>some <b>bold</b> text</p>")
    assert_false(p.has_child(""))
    assert_equal(len(p.children("")), 0)
    assert_equal(len(p.find_all("")), 0)
    with assert_raises(contains='XML.child: no child element ""'):
        _ = p.child("")


def test_forbidden_characters_raise_when_saved() raises -> None:
    var path = _scratch("forbidden.xml")
    var doc = XML("a")
    doc.append("b").set_text("x\x01y")
    with assert_raises(
        contains=(
            "XML.save: the text of <b> must not hold a character XML can't"
            " write: /tmp/create_test_xml/forbidden.xml"
        )
    ):
        doc.save(path)
    assert_equal(String(doc), "<a><b>x\uFFFDy</b></a>")
    doc.child("b").set_text("tab\tline\n\uFFFD")  # all allowed
    doc.save(path)
    assert_equal(XML.load(path).text(), "tab\tline\n\uFFFD")
    doc.child("b").set("c", "\uFFFF")
    with assert_raises(
        contains='XML.save: attribute "c" of <b> must not hold a character'
    ):
        doc.save(path)
    assert_equal(doc.child("b").string("c"), "\uFFFF")


def test_a_large_float_is_set_exactly() raises -> None:
    var a = XML("a")
    a.set("x", 386785447647336768.0)
    assert_equal(a.float("x"), 386785447647336768.0)


def test_a_whole_float_reads_as_an_int() raises -> None:
    var a = XML("a")
    a.set("x", 1200.0)
    assert_equal(a.int("x"), 1200)
    a.set("x", 1200.5)
    with assert_raises(
        contains='attribute "x" of <a> must hold a whole number'
    ):
        _ = a.int("x")


def _int_error(element: XML) -> String:
    try:
        return String(element.int("x"))
    except e:
        return String(e)


def test_a_bad_value_names_its_element_and_place() raises -> None:
    var path = _scratch("places.xml")
    with open(path, "w") as f:
        f.write(
            "<?xml version='1.0'?>\n<map>\n  <!--\n--><a x='1'/>"
            "<a\n  x='left'/>\n  <b/>\n</map>\n"
        )
    var map = XML.load(path)
    var second = map.children("a")[1]
    var expected = (
        'XML.int: attribute "x" of <a> must hold a whole number, got "left"'
    )
    assert_equal(_int_error(second), String(expected, ": ", path, ":4:14"))
    assert_equal(
        _int_error(second.detach()), String(expected, ": ", path, ":4:14")
    )
    assert_equal(
        _int_error(map.child("b")),
        String('XML.int: no attribute "x" of <b>: ', path, ":6:3"),
    )
    with assert_raises(
        contains=String('no child element "c" in <map>: ', path, ":2:1")
    ):
        _ = map.child("c")
    var built = XML("built")
    built.append(second)  # a copy, which is in no file
    assert_equal(_int_error(built.child("a")), expected)


def test_every_kind_of_number_is_stored() raises -> None:
    var a = XML("a")
    a.set("x", UInt8(200))
    a.set("y", Float32(0.1))
    assert_equal(String(a), '<a x="200" y="0.1"/>')


def test_attributes_can_be_given_together() raises -> None:
    var scores = XML("scores", {"version": 2})
    var entry = scores.append(
        "score", {"name": "Ada", "points": 1200, "best": True}
    )
    entry.append("note").set_text("first")
    scores.append(XML("score", {"name": "Grace"}))
    assert_equal(
        String(scores),
        (
            '<scores version="2"><score name="Ada" points="1200" best="true">'
            '<note>first</note></score><score name="Grace"/></scores>'
        ),
    )


def test_a_missing_attribute_reads_as_the_default() raises -> None:
    var a = XML("a", {"x": 1, "blank": ""})
    assert_equal(a.int("x", default=5), 1)
    assert_equal(a.int("y", default=5), 5)
    assert_equal(a.float("y", default=5), 5.0)
    assert_true(a.bool("y", default=True))
    assert_true(a.bool("x", default=False))
    assert_equal(a.string("y", default="none"), "none")
    assert_equal(a.string("blank", default="none"), "")
    with assert_raises(contains='attribute "blank" of <a> must hold'):
        _ = a.int("blank", default=5)


def test_text_reads_and_writes_as_numbers_and_bools() raises -> None:
    var doc = XML.parse("<s>\n<volume> 0.8 </volume><lives>3.0</lives></s>")
    assert_equal(doc.child("volume").float(), 0.8)
    assert_equal(doc.child("lives").int(), 3)
    doc.child("volume").set_text(0.5)
    doc.child("lives").set_text(4)
    var sound = doc.append("sound")
    sound.set_text(True)
    assert_true(sound.bool())
    assert_equal(
        String(doc),
        "<s><volume>0.5</volume><lives>4</lives><sound>true</sound></s>",
    )
    with assert_raises(
        contains=(
            "XML.int: the text of <volume> must hold a whole number, got"
            ' "0.5": <input>:2:1'
        )
    ):
        _ = doc.child("volume").int()
    with assert_raises(
        contains='XML.float: the text of <sound> must hold a number, got "true"'
    ):
        _ = sound.float()
    with assert_raises(contains="XML.bool: the text of <lives> must hold"):
        _ = doc.child("lives").bool()


def test_format_indents_as_save_does() raises -> None:
    var doc = XML.parse("<a><b x='1'/><c>text</c></a>")
    assert_equal(doc.format(), '<a>\n  <b x="1"/>\n  <c>text</c>\n</a>')
    assert_equal(doc.format(indent=0), String(doc))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
