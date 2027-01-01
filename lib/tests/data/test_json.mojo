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
from create.data import JSON
from create.data.json import _ReadJSON, _SaveJSON
from std.os import makedirs

comptime FIXTURES = "../fixtures/data/"
comptime SCRATCH = "/tmp/create_test_json/"


def _scratch(name: String) raises -> String:
    makedirs(SCRATCH, exist_ok=True)
    return SCRATCH + name


def _read(path: String) raises -> String:
    with open(source_path(path), "r") as f:
        return f.read()


def _round_trips(text: String) raises -> None:
    """Printing a parsed document gives text that parses to the same print."""
    var once = String(JSON.parse(text))
    assert_equal(String(JSON.parse(once)), once)


def test_reads_nested_values() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    assert_equal(config["title"].string(), "Bouncing")
    assert_false(config["debug"].bool())
    assert_equal(config["volume"].float(), 0.8)
    assert_equal(config["player"]["speed"].float(), 2.5)
    assert_equal(config["player"]["lives"].int(), 3)
    assert_true(config["player"]["name"].is_null())
    assert_equal(config["enemies"][1]["name"].string(), "bat")


def _kinds(value: JSON) -> String:
    """The name of every `is_` method that is true of `value`."""
    var names = String()
    if value.is_object():
        names += "object "
    if value.is_array():
        names += "array "
    if value.is_string():
        names += "string "
    if value.is_number():
        names += "number "
    if value.is_bool():
        names += "bool "
    if value.is_null():
        names += "null "
    return names


def test_each_value_is_exactly_one_kind() raises -> None:
    assert_equal(_kinds(JSON.parse("{}")), "object ")
    assert_equal(_kinds(JSON.parse("[]")), "array ")
    assert_equal(_kinds(JSON.parse('""')), "string ")
    assert_equal(_kinds(JSON.parse("0")), "number ")
    assert_equal(_kinds(JSON.parse("0.5")), "number ")
    assert_equal(_kinds(JSON.parse("false")), "bool ")
    assert_equal(_kinds(JSON.parse("null")), "null ")


def test_len_and_contains() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    assert_equal(len(config["enemies"]), 2)
    assert_equal(len(config["player"]), 3)
    assert_equal(len(config["title"]), 0)
    assert_true("player" in config)
    assert_false("score" in config)
    assert_false("x" in config["enemies"])


def test_keys_keep_document_order() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    assert_equal(
        config.keys(),
        ["title", "debug", "volume", "player", "enemies", "seed"],
    )


def test_values_of_an_array_and_an_object() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var total = 0
    for enemy in config["enemies"].values():
        total += enemy["hp"].int()
    assert_equal(total, 6)
    var values = config["player"].values()
    assert_equal(len(values), 3)
    assert_equal(values[0].float(), 2.5)
    with assert_raises(
        contains=(
            'JSON.values: expected an array or an object at ["title"], got a'
            " string"
        )
    ):
        _ = config["title"].values()


def test_items_pair_an_objects_keys_with_its_values() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var keys = List[String]()
    for key, value in config["player"].items():
        keys.append(key)
        assert_equal(String(value), String(config["player"][key]))
    assert_equal(keys, config["player"].keys())
    with assert_raises(
        contains='JSON.items: expected an object at ["enemies"], got an array'
    ):
        _ = config["enemies"].items()


def test_int_is_exact_and_strict() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    assert_equal(config["seed"].int(), 9007199254740993)  # beyond a float's
    assert_equal(JSON.parse("-0").int(), 0)
    assert_equal(JSON.parse("3.0").int(), 3)
    assert_equal(JSON.parse("3e2").int(), 300)
    with assert_raises(contains="JSON.int: expected a whole number, got 1.5"):
        _ = JSON.parse("1.5").int()
    with assert_raises(
        contains=String(
            "JSON.int: the number must fit in an Int, got ", Float64(1.0e30)
        )
    ):
        _ = JSON.parse("1e30").int()
    with assert_raises(contains="JSON.int: expected a whole number, got inf"):
        _ = JSON(Float64.max * 2).int()


def test_int_checks_the_signed_range_of_whole_floats() raises -> None:
    assert_equal(JSON.parse("-9223372036854775808.0").int(), Int.min)
    with assert_raises(contains="JSON.int: the number must fit in an Int"):
        _ = JSON.parse("9223372036854775808.0").int()
    with assert_raises(contains="JSON.int: the number must fit in an Int"):
        _ = JSON.parse("-9223372036854777856.0").int()


def test_integers_beyond_64_bits_read_as_floats() raises -> None:
    var big = JSON.parse("123456789012345678901234567890")
    assert_equal(big.float(), 1.2345678901234568e29)
    assert_equal(
        JSON.parse("0.000000000000000000001234567890123456789012").float(),
        1.234567890123456789e-21,
    )
    assert_equal(
        JSON.parse("-1234567890123456789012.5e-3").float(),
        -1.2345678901234568e18,
    )


def test_numbers_follow_the_grammar() raises -> None:
    assert_equal(JSON.parse("-12.5e-1").float(), -1.25)
    assert_equal(JSON.parse("0.5").float(), 0.5)
    for bad in ["01", "+1", ".5", "1.", "1e", "-", "0x10"]:
        with assert_raises(contains="JSON.parse: "):
            _ = JSON.parse(bad)


def test_strings_decode_escapes_to_utf8() raises -> None:
    var doc = JSON.load(FIXTURES + "unicode.json")
    assert_equal(doc["plain"].string(), "café")
    assert_equal(doc["raw"].string(), "café")
    assert_equal(doc["pair"].string(), "😀")
    assert_equal(doc["escapes"].string(), 'a"b\\c/d\n\t')
    assert_equal(len(doc["empty"]), 0)
    assert_equal(len(doc["none"]), 0)


def test_bad_surrogates_raise() raises -> None:
    with assert_raises(
        contains="JSON.parse: unpaired high surrogate: <input>:1:8"
    ):
        _ = JSON.parse('"\\ud83d"')
    with assert_raises(
        contains="JSON.parse: unpaired low surrogate: <input>:1:8"
    ):
        _ = JSON.parse('"\\ude00"')


def test_repeated_key_keeps_the_last() raises -> None:
    var doc = JSON.parse('{"a": 1, "b": 2, "a": 3}')
    assert_equal(doc["a"].int(), 3)
    assert_equal(doc.keys(), ["a", "b"])


def test_wrong_kind_and_missing_raise_naming_them() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    with assert_raises(contains='JSON.__getitem__: no key "score"'):
        _ = config["score"]
    with assert_raises(
        contains=(
            'JSON.__getitem__: array index at ["enemies"] must be 0 or more'
            " and less than 2, got 2"
        )
    ):
        _ = config["enemies"][2]
    with assert_raises(
        contains='JSON.float: expected a number at ["title"], got a string'
    ):
        _ = config["title"].float()
    with assert_raises(
        contains=(
            'JSON.__getitem__: expected an object at ["enemies"], got an array'
        )
    ):
        _ = config["enemies"]["x"]
    with assert_raises(
        contains="JSON.__getitem__: expected an array, got an object"
    ):
        _ = config[0]


def test_malformed_input_names_line_and_column() raises -> None:
    var path = source_path(FIXTURES + "bad_comma.json")
    with assert_raises(
        contains=String('JSON.load: expected a value, got "]": ', path, ":3:14")
    ):
        _ = JSON.load(FIXTURES + "bad_comma.json")
    with assert_raises(
        contains="JSON.parse: unexpected text after the value: <input>:1:4"
    ):
        _ = JSON.parse("{} x")
    with assert_raises(contains="JSON.parse: unterminated string: <input>:1:1"):
        _ = JSON.parse('"abc')
    with assert_raises(
        contains='JSON.parse: expected ":" after a key: <input>:1:6'
    ):
        _ = JSON.parse('{"a" 1}')
    with assert_raises(
        contains="JSON.parse: expected a key in quotes: <input>:1:2"
    ):
        _ = JSON.parse("{a: 1}")
    with assert_raises(contains="JSON.parse: expected true: <input>:1:4"):
        _ = JSON.parse("tru")
    with assert_raises(
        contains="JSON.parse: expected a value, got end of input: <input>:1:4"
    ):
        _ = JSON.parse("   ")
    with assert_raises(
        contains="JSON.parse: control character in a string: <input>:1:3"
    ):
        _ = JSON.parse('"a\nb"')


def test_missing_comma_names_the_next_value() raises:
    with assert_raises(
        contains='JSON.parse: expected "," after a value: <input>:1:4'
    ):
        _ = JSON.parse("[1 2]")


def test_file_errors_name_the_path() raises:
    with assert_raises(
        contains=(
            "JSON.load: cannot open the file (not a directory):"
            " /dev/null/config.json"
        )
    ):
        _ = JSON.load("/dev/null/config.json")
    with assert_raises(
        contains="JSON.save: cannot create the folder (file exists): /dev/null"
    ):
        JSON.object().save("/dev/null/config.json")


def test_deep_nesting_raises_instead_of_crashing() raises -> None:
    var text = String()
    for _ in range(10000):
        text += "["
    with assert_raises(
        contains="JSON.parse: nested deeper than 512 levels: <input>:1:513"
    ):
        _ = JSON.parse(text)
    var ok = String()
    for _ in range(512):
        ok += "["
    for _ in range(512):
        ok += "]"
    assert_true(JSON.parse(ok).is_array())


def test_prints_as_compact_json() raises -> None:
    assert_equal(
        String(JSON.parse('{ "a" : [1, 2.5, true, null], "b": "x\\ny" }')),
        '{"a":[1,2.5,true,null],"b":"x\\ny"}',
    )
    assert_equal(String(JSON.parse('"\\u0001"')), '"\\u0001"')
    var config = JSON.load(FIXTURES + "config.json")
    assert_equal(
        String(config["player"]), '{"speed":2.5,"lives":3,"name":null}'
    )


def test_every_fixture_round_trips() raises -> None:
    for name in ["config.json", "unicode.json"]:
        with open(source_path(FIXTURES + name), "r") as f:
            _round_trips(f.read())
    _round_trips("[0.1, 1e-7, -0.0, 1.7976931348623157e308, 5e-324]")


def test_root_preamble_reaches_json() raises -> None:
    from create import JSON as RootJSON

    assert_equal(RootJSON.parse("[1]")[0].int(), 1)


def test_nested_assignment_lands_in_the_document() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    config["player"]["speed"] = 3.0
    config["enemies"][0]["hp"] = 9
    config["player"]["name"] = "Ada"
    assert_equal(config["player"]["speed"].float(), 3.0)
    assert_equal(config["enemies"][0]["hp"].int(), 9)
    assert_equal(config["player"]["name"].string(), "Ada")


def test_editing_items_in_a_loop() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    for enemy in config["enemies"].values():
        enemy["hp"] = enemy["hp"].int() - 1
    assert_equal(
        String(config["enemies"]),
        '[{"name":"slime","hp":3},{"name":"bat","hp":1}]',
    )


def test_a_value_read_from_a_document_aliases_it() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var player = config["player"]
    player["speed"] = 4.0
    assert_equal(config["player"]["speed"].float(), 4.0)


def test_a_detached_value_is_independent() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var copied = config.detach()
    copied["x"] = 1
    copied["player"]["lives"] = 0
    assert_false("x" in config)
    assert_equal(config["player"]["lives"].int(), 3)
    assert_equal(copied["player"]["lives"].int(), 0)
    var player = config["player"].detach()
    player["lives"] = 7
    assert_equal(config["player"]["lives"].int(), 3)


def test_a_copy_shares_the_document() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var copied = config.copy()
    copied["player"]["lives"] = 0
    assert_equal(config["player"]["lives"].int(), 0)
    var enemies = config["enemies"].values().copy()
    enemies[0]["hp"] = 99
    assert_equal(config["enemies"][0]["hp"].int(), 99)


def test_a_document_nested_deeper_than_parse_allows_writes() raises -> None:
    # Built by code, 2000 levels deep: past `parse`'s limit of 512.
    var doc = JSON.array()
    var inner = doc
    for _ in range(2000):
        inner.append(JSON.array())
        inner = inner[0]
    inner.append(1.5)
    assert_equal(String(doc), "[" * 2001 + "1.5" + "]" * 2001)
    var path = _scratch("deep.json")
    doc.save(path, indent=0)
    assert_equal(_read(path), "[" * 2001 + "1.5" + "]" * 2001 + "\n")
    inner[0] = Float64.max * 2
    with assert_raises(contains="[0]" * 2001 + " must be a finite number"):
        doc.save(path)


def test_a_value_set_twice_is_two_values() raises -> None:
    var doc = JSON.object()
    var point = JSON.object()
    point["x"] = 1
    doc["a"] = point
    doc["b"] = point
    doc["a"]["x"] = 2
    assert_equal(doc["b"]["x"].int(), 1)
    point["x"] = 5
    assert_equal(doc["a"]["x"].int(), 2)
    doc["c"] = doc["a"]  # within one document: copied too
    doc["c"]["x"] = 3
    assert_equal(doc["a"]["x"].int(), 2)


def test_assigning_a_value_to_itself_changes_nothing() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var before = String(config)
    config["player"] = config["player"]
    config["enemies"][1] = config["enemies"][1]
    assert_equal(String(config), before)


def test_build_a_document() raises -> None:
    var save = JSON.object()
    save["level"] = 3
    save["name"] = "Ada"
    save["ratio"] = 0.5
    save["done"] = False
    save["none"] = JSON.null()
    var path = JSON.array()
    path.append(1.5)
    path.append(JSON.object())
    path[1]["y"] = 2
    save["path"] = path
    save["level"] = 4  # replaces in place, order kept
    assert_equal(
        String(save),
        '{"level":4,"name":"Ada","ratio":0.5,"done":false,"none":null,'
        + '"path":[1.5,{"y":2}]}',
    )


def test_get_falls_back_to_the_default() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    assert_equal(config.get("volume", 1.0).float(), 0.8)
    assert_equal(config.get("music", 0.5).float(), 0.5)
    assert_equal(config.get("lives", 3).int(), 3)
    with assert_raises(
        contains='JSON.get: expected an object at ["enemies"], got an array'
    ):
        _ = config["enemies"].get("x", 1)


def test_remove() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    config.remove("debug")
    config["enemies"].remove(0)
    assert_false("debug" in config)
    assert_equal(len(config["enemies"]), 1)
    assert_equal(config["enemies"][0]["name"].string(), "bat")
    with assert_raises(contains='JSON.remove: no key "debug"'):
        config.remove("debug")
    with assert_raises(
        contains=(
            'JSON.remove: array index at ["enemies"] must be 0 or more and'
            " less than 1, got 1"
        )
    ):
        config["enemies"].remove(1)


def test_edits_check_the_kind_and_range() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    with assert_raises(
        contains=(
            'JSON.__setitem__: expected an object at ["enemies"], got an array'
        )
    ):
        config["enemies"]["x"] = 1
    with assert_raises(
        contains=(
            'JSON.__setitem__: array index at ["enemies"] must be 0 or more'
            " and less than 2, got 5"
        )
    ):
        config["enemies"][5] = 1
    with assert_raises(
        contains="JSON.append: expected an array, got an object"
    ):
        config.append(1)


def test_detach_drops_what_edits_left_behind() raises -> None:
    var doc = JSON.object()
    for i in range(100):
        doc["value"] = i
    assert_equal(len(doc._document[].nodes), 101)
    var copied = doc.detach()
    assert_equal(len(copied._document[].nodes), 2)
    assert_equal(copied["value"].int(), 99)


def test_int_stays_exact_when_built() raises -> None:
    var doc = JSON.object()
    doc["seed"] = 9007199254740993
    assert_equal(String(doc), '{"seed":9007199254740993}')


def test_save_indents_by_default() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    config["empty"] = JSON.object()
    config["none"] = JSON.array()
    var path = _scratch("indented.json")
    config.save(path)
    assert_equal(_read(path), _read(FIXTURES + "config_indented.json"))


def test_save_compact() raises -> None:
    var path = _scratch("compact.json")
    var config = JSON.load(FIXTURES + "config.json")
    config.save(path, indent=0)
    assert_equal(_read(path), String(config) + "\n")


def test_every_fixture_survives_save_and_load() raises -> None:
    for name in ["config.json", "unicode.json", "config_indented.json"]:
        var original = JSON.load(FIXTURES + name)
        for indent in [0, 2, 4]:
            var path = _scratch("round_trip.json")
            original.save(path, indent=indent)
            assert_equal(String(JSON.load(path)), String(original))


def test_save_writes_only_the_value_and_what_it_reaches() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    for i in range(10):
        config["player"]["lives"] = i
    var path = _scratch("player.json")
    config["player"].save(path, indent=0)
    assert_equal(_read(path), '{"speed":2.5,"lives":9,"name":null}\n')


def test_a_file_that_cant_be_read_names_the_reason() raises -> None:
    makedirs(SCRATCH, exist_ok=True)
    with assert_raises(
        contains=(
            "JSON.load: cannot read the file (is a directory):"
            " /tmp/create_test_json/"
        )
    ):
        _ = JSON.load(SCRATCH)


def test_save_refuses_a_non_finite_number() raises -> None:
    var doc = JSON.object()
    doc["list"] = JSON.array()
    doc["list"].append(1.0)
    doc["list"].append(Float64.max * 2)
    with assert_raises(
        contains=(
            'JSON.save: ["list"][1] must be a finite number:'
            " /tmp/create_test_json/inf.json"
        )
    ):
        doc.save(_scratch("inf.json"))
    with assert_raises(
        contains=(
            "JSON.save: the value must be a finite number:"
            " /tmp/create_test_json/inf.json"
        )
    ):
        JSON(Float64.max * 2).save(_scratch("inf.json"))
    assert_equal(String(doc), '{"list":[1.0,null]}')  # printing can't raise


def test_a_parse_from_another_layout_is_refused() raises -> None:
    # The library parses, and refuses a program whose `JSON` is laid out
    # differently from its own rather than write one.
    var text = String("{}")
    var json = Slot(Optional[JSON]())
    var error = Slot(String())
    var ok = entry[_ReadJSON, "create_json_parse"]()(
        address(text), json.address(), layout_of[JSON]() + 1, error.address()
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    assert_false(Bool(json^.take()))
    _ = text^


def test_a_save_from_another_layout_is_refused() raises -> None:
    var value = JSON.parse("{}")
    var path = String("/nonexistent/a.json")
    var error = Slot(String())
    var ok = entry[_SaveJSON, "create_json_save"]()(
        address(value),
        address(path),
        2,
        layout_of[JSON]() + 1,
        error.address(),
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    _ = value^
    _ = path^


def test_large_floats_print_as_text_that_reads_back_equal() raises -> None:
    # The first is halfway between two floats in its shortest digits. The
    # rest are the floats either side of numbers that can be, up to 1e35.
    assert_equal(String(JSON(386785447647336768.0)), "3.8678544764733677e+17")
    assert_equal(String(JSON(1.0e300)), "1e+300")
    for power in range(1, 24):
        var five = 5**power
        var odd = ((1 << 53) // five + 1) | 1
        for doublings in range(1, 70):
            for side in range(2):
                var x = Float64(odd * five // 2 + side) * 2.0**doublings
                assert_equal(JSON.parse(String(JSON(x))).float(), x)
                assert_equal(JSON.parse(String(JSON(-x))).float(), -x)


def _int_error(value: JSON) -> String:
    try:
        return String(value.int())
    except e:
        return String(e)


def test_a_bad_value_names_its_path_and_file() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var file = source_path(FIXTURES + "config.json")
    var enemies = config["enemies"]
    assert_equal(
        _int_error(enemies[1]["name"]),
        'JSON.int: expected a number at ["enemies"][1]["name"], got a string: '
        + file,
    )
    enemies[1]["hp"] = 1.5
    enemies.remove(0)  # the path is the value's place now
    assert_equal(
        _int_error(enemies[0]["hp"]),
        'JSON.int: expected a whole number at ["enemies"][0]["hp"], got 1.5: '
        + file,
    )
    with assert_raises(
        contains=String('no key "speed" at ["enemies"][0]: ', file)
    ):
        _ = enemies[0]["speed"]
    var removed = enemies[0]["name"]
    enemies.remove(0)
    assert_equal(
        _int_error(removed),
        "JSON.int: expected a number, got a string: " + file,
    )
    assert_equal(
        _int_error(config["player"].detach()["speed"]),
        'JSON.int: expected a whole number at ["speed"], got 2.5',
    )
    assert_equal(
        _int_error(JSON("x")), "JSON.int: expected a number, got a string"
    )


def test_every_kind_of_number_is_stored() raises -> None:
    var doc = JSON.array()
    doc.append(UInt8(200))
    doc.append(Float32(0.1))
    doc.append(12)
    doc.append(1.5)
    assert_equal(String(doc), "[200,0.1,12,1.5]")
    assert_equal(doc[0].int(), 200)
    assert_equal(Float32(doc[1].float()), Float32(0.1))


def test_literals_build_a_document() raises -> None:
    var level = 3
    var name = String("Ada")
    var save: JSON = {
        "level": level,
        "name": name,
        "sound": True,
        "player": {"x": 120.5, "y": -40},
        "inventory": ["sword", ["rope", 2], {}],
        "none": [],
        "nothing": JSON.null(),
    }
    assert_equal(
        String(save),
        '{"level":3,"name":"Ada","sound":true,"player":{"x":120.5,"y":-40},'
        + '"inventory":["sword",["rope",2],{}],"none":[],"nothing":null}',
    )
    save["player"] = {"x": 1}
    save["inventory"] = ["axe"]
    save["inventory"].append({"kind": "bow", "arrows": 12})
    save["player"]["x"] = 2
    assert_equal(String(save["player"]), '{"x":2}')
    assert_equal(
        String(save["inventory"]), '["axe",{"kind":"bow","arrows":12}]'
    )
    assert_true(save.get("missing", {}).is_object())
    var twice: JSON = {"a": 1, "b": 2, "a": 3}
    assert_equal(String(twice), '{"a":3,"b":2}')


def test_a_value_put_in_a_literal_is_copied() raises -> None:
    var point: JSON = {"x": 1}
    var doc: JSON = {"a": point, "b": [point]}
    point["x"] = 2
    doc["a"]["x"] = 3
    assert_equal(String(doc), '{"a":{"x":3},"b":[{"x":1}]}')


def test_format_indents_as_save_does() raises -> None:
    var config = JSON.load(FIXTURES + "config.json")
    var path = _scratch("format.json")
    for indent in [0, 2, 4]:
        config.save(path, indent=indent)
        assert_equal(config.format(indent=indent) + "\n", _read(path))
    assert_equal(config["player"].format(indent=0), String(config["player"]))
    assert_equal(JSON.parse('{"a":[1]}').format(), '{\n  "a": [\n    1\n  ]\n}')
    assert_equal(JSON(Float64.max * 2).format(), "null")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
