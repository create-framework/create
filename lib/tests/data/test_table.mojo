from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from create.files import source_path
from create.data import Table
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    entry,
    layout_of,
)
from create.data.table import _ReadTable, _SaveTable, _parse_delimited
from std.os import makedirs

comptime FIXTURES = "../fixtures/data/"
comptime SCRATCH = "/tmp/create_test_table/"


def _scratch(name: String) raises -> String:
    makedirs(SCRATCH, exist_ok=True)
    return SCRATCH + name


def _read(path: String) raises -> String:
    with open(source_path(path), "r") as f:
        return f.read()


def test_load_reads_header_and_rows() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    assert_equal(t.row_count(), 3)
    assert_equal(t.column_count(), 3)
    assert_equal(t.columns(), ["name", "score", "level"])
    assert_equal(t.row(0).string("name"), "Ada")
    assert_equal(t.row(2).string("level"), "4")


def test_typed_reads_parse_the_cell() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    assert_equal(t.row(0).int("score"), 120)
    assert_equal(t.row(1).float("score"), 95.0)
    assert_equal(t.row(1).int(2), 2)
    assert_equal(t.row(0).string(0), "Ada")


def test_rows_iterate_by_reference() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    var total = 0
    for ref row in t.rows():
        total += row.int("score")
    assert_equal(total, 310)


def test_tsv_separator_comes_from_the_extension() raises -> None:
    var t = Table.load(FIXTURES + "scores.tsv")
    assert_equal(t.column_count(), 3)
    assert_equal(t.row(1).string("name"), "Bob")


def test_separator_can_be_named() raises -> None:
    var t = Table.parse("a;b\n1;2\n", separator=";")
    assert_equal(t.row(0).int("b"), 2)


def test_load_and_save_take_a_named_separator() raises -> None:
    var path = _scratch("semicolons.csv")
    Table.parse("a,b\n1,2\n").save(path, separator=";")
    assert_equal(_read(path), "a;b\n1;2\n")
    assert_equal(Table.load(path, separator=";").row(0).int("b"), 2)


def test_quoted_fields_keep_separators_quotes_and_newlines() raises -> None:
    var t = Table.load(FIXTURES + "quoted.csv")
    assert_equal(t.columns(), ["name", "quote", "note"])  # BOM stripped
    assert_equal(t.row_count(), 3)  # blank line skipped
    assert_equal(t.row(0).string("name"), "Smith, Jo")
    assert_equal(t.row(0).string("quote"), 'She said "hi"')
    assert_equal(t.row(0).string("note"), "line one\nline two")


def test_empty_fields_are_kept() raises -> None:
    var t = Table.load(FIXTURES + "quoted.csv")
    assert_equal(t.row(1).string("name"), "Plain")
    assert_equal(t.row(1).string("quote"), "")
    assert_equal(t.row(1).string("note"), "")
    assert_equal(t.row(2).string("name"), "")
    assert_equal(t.row(2).string("quote"), "x")
    assert_equal(t.row(2).string("note"), "")


def test_trailing_separator_is_an_empty_last_field() raises -> None:
    var records = _parse_delimited("a,b,\n,x\n", ",", "<test>")
    assert_equal(len(records), 2)
    assert_equal(records[0].cells, ["a", "b", ""])
    assert_equal(records[1].cells, ["", "x"])


def test_quote_inside_an_unquoted_field_is_literal() raises -> None:
    var t = Table.parse('size\n5" screen\n')
    assert_equal(t.row(0).string("size"), '5" screen')


def test_short_row_reads_missing_cells_as_empty() raises -> None:
    var t = Table.parse("a,b,c\n1\n")
    assert_equal(t.row(0).string("c"), "")


def test_no_header_reads_every_line_as_a_row() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv", header=False)
    assert_equal(t.row_count(), 4)
    assert_equal(t.column_count(), 3)
    assert_equal(len(t.columns()), 0)
    assert_false(t.has_column("name"))
    assert_equal(t.row(0).string(0), "name")
    with assert_raises(
        contains=(
            'TableRow.string: cannot find column "name" in a table without a'
            " header"
        )
    ):
        _ = t.row(0).string("name")


def test_has_column() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    assert_true(t.has_column("score"))
    assert_false(t.has_column("time"))


def test_unterminated_quote_names_where_it_opened() raises -> None:
    var path = source_path(FIXTURES + "bad_quote.csv")
    with assert_raises(
        contains=String("Table.load: unterminated quote: ", path, ":2:5")
    ):
        _ = Table.load(FIXTURES + "bad_quote.csv")


def test_text_after_a_closing_quote_raises() raises -> None:
    with assert_raises(
        contains=(
            "Table.parse: expected a separator after the closing quote:"
            " <input>:2:4"
        )
    ):
        _ = Table.parse('a\n"x"y\n')


def test_missing_column_raises_naming_it() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    with assert_raises(contains='TableRow.string: no column "time"'):
        _ = t.row(0).string("time")
    with assert_raises(
        contains=(
            "TableRow.string: column index must be 0 or more and less than 3,"
            " got 3"
        )
    ):
        _ = t.row(0).string(3)


def test_non_number_raises_with_the_cell() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    with assert_raises(
        contains='TableRow.float: column "name" must hold a number, got "Ada"'
    ):
        _ = t.row(0).float("name")
    with assert_raises(
        contains='TableRow.int: column "x" must hold a whole number, got "1.5"'
    ):
        _ = Table.parse("x\n1.5\n").row(0).int("x")


def test_accessing_a_missing_row_raises() raises:
    var t = Table.parse("a\n1\n")
    with assert_raises(
        contains="Table.row: row index must be 0 or more and less than 1, got 1"
    ):
        _ = t.row(1)


def test_file_errors_name_the_path() raises:
    with assert_raises(
        contains=(
            "Table.load: cannot open the file (not a directory):"
            " /dev/null/scores.csv"
        )
    ):
        _ = Table.load("/dev/null/scores.csv")
    with assert_raises(
        contains="Table.save: cannot create the folder (file exists): /dev/null"
    ):
        Table(["a"]).save("/dev/null/scores.csv")


def test_root_preamble_reaches_table() raises -> None:
    from create import Table as RootTable

    assert_equal(RootTable.parse("a\n1\n").row_count(), 1)


def test_edits_through_row_land_in_the_table() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    t.row(1).set("score", 99)
    for ref row in t.rows():
        row.set("level", row.int("level") + 1)
    assert_equal(t.row(1).int("score"), 99)
    assert_equal(t.row(0).int("level"), 4)
    assert_equal(t.row(2).int("level"), 5)


def test_add_row_returns_the_new_row() raises -> None:
    var t = Table(["name", "score"])
    ref row = t.add_row()
    row.set("name", "Ada")
    row.set("score", 120)
    assert_equal(t.row_count(), 1)
    assert_equal(t.row(t.row_count() - 1).string("name"), "Ada")
    assert_equal(t.row(0).int("score"), 120)


def test_add_row_of_cells_checks_the_width() raises -> None:
    var t = Table(["name", "score"])
    t.add_row(["Bob", "95"])
    assert_equal(t.row(0).int("score"), 95)
    with assert_raises(
        contains="Table.add_row: the row must hold 2 cells, got 3"
    ):
        t.add_row(["a", "b", "c"])


def test_add_row_widens_a_table_without_header() raises -> None:
    var t = Table.parse("1,2\n", header=False)
    t.add_row(["3", "4", "5"])
    assert_equal(t.column_count(), 3)
    assert_equal(t.row(0).string(2), "")
    assert_equal(t.row(1).int(2), 5)


def test_set_by_index_and_float() raises -> None:
    var t = Table(["x", "y"])
    ref row = t.add_row()
    row.set(1, 2.5)
    row.set(0, "a")
    assert_equal(t.row(0).float("y"), 2.5)
    assert_equal(t.row(0).string("x"), "a")
    with assert_raises(
        contains=(
            "TableRow.set: column index must be 0 or more and less than 2,"
            " got 2"
        )
    ):
        t.row(0).set(2, 1)
    with assert_raises(contains='TableRow.set: no column "z"'):
        t.row(0).set("z", 1)


def test_bool_reads_and_writes_truth_values() raises -> None:
    var t = Table.parse("done,flag\nTrue,0\n1,FALSE\nmaybe,\n")
    assert_true(t.row(0).bool("done"))
    assert_false(t.row(0).bool(1))
    assert_true(t.row(1).bool("done"))
    assert_false(t.row(1).bool("flag"))
    with assert_raises(
        contains=(
            'TableRow.bool: column "done" must hold true or false, got "maybe"'
        )
    ):
        _ = t.row(2).bool("done")
    t.row(2).set("flag", True)
    assert_equal(t.row(2).string("flag"), "true")
    t.row(2).set(0, False)
    assert_false(t.row(2).bool("done"))


def test_add_column_reaches_every_row() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    t.add_column("time")
    assert_equal(t.column_count(), 4)
    assert_equal(t.row(0).string("time"), "")
    t.row(2).set("time", 1.5)
    assert_equal(t.row(2).float("time"), 1.5)
    with assert_raises(
        contains='Table.add_column: column already exists, got "name"'
    ):
        t.add_column("name")


def test_add_column_leaves_a_copy_alone() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    var before = t.copy()
    t.add_column("time")
    assert_equal(before.column_count(), 3)
    assert_false(before.has_column("time"))


def test_remove_column_reaches_every_row() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    var before = t.copy()
    t.remove_column("score")
    assert_equal(t.columns(), ["name", "level"])
    assert_equal(t.row(2).string("level"), "4")
    assert_equal(t.row(2).string(1), "4")
    t.remove_column(0)
    assert_equal(t.columns(), ["level"])
    assert_equal(t.row(0).string(0), t.row(0).string("level"))
    assert_equal(before.column_count(), 3)
    with assert_raises(contains='Table.remove_column: no column "name"'):
        t.remove_column("name")
    with assert_raises(
        contains=(
            "Table.remove_column: column index must be 0 or more and less than"
            " 1, got 1"
        )
    ):
        t.remove_column(1)


def test_remove_row() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    t.remove_row(0)
    assert_equal(t.row_count(), 2)
    assert_equal(t.row(0).string("name"), "Bob")
    with assert_raises(
        contains=(
            "Table.remove_row: row index must be 0 or more and less than 2,"
            " got 2"
        )
    ):
        t.remove_row(2)


def test_save_writes_a_loaded_file_back_unchanged() raises -> None:
    var path = _scratch("scores.csv")
    Table.load(FIXTURES + "scores.csv").save(path)
    assert_equal(_read(path), _read(FIXTURES + "scores.csv"))
    var tsv = _scratch("scores.tsv")
    Table.load(FIXTURES + "scores.tsv").save(tsv)
    assert_equal(_read(tsv), _read(FIXTURES + "scores.tsv"))


def test_save_quotes_only_what_needs_it() raises -> None:
    var path = _scratch("quoted.csv")
    var t = Table.load(FIXTURES + "quoted.csv")
    t.save(path)
    var back = Table.load(path)
    assert_equal(back.row_count(), t.row_count())
    for i in range(t.row_count()):
        for c in range(t.column_count()):
            assert_equal(back.row(i).string(c), t.row(i).string(c))
    assert_true(_read(path).startswith("name,quote,note\n"))
    assert_true('"She said ""hi"""' in _read(path))


def test_saved_numbers_read_back_equal() raises -> None:
    var path = _scratch("numbers.csv")
    var t = Table(["x"])
    t.add_row().set("x", 0.1)
    t.add_row().set("x", -2.0e-7)
    t.save(path)
    var back = Table.load(path)
    assert_equal(back.row(0).float("x"), 0.1)
    assert_equal(back.row(1).float("x"), -2.0e-7)


def test_a_lone_empty_field_survives_saving() raises -> None:
    var path = _scratch("lone.csv")
    var t = Table(["x"])
    _ = t.add_row()
    t.add_row(["1"])
    t.save(path)
    var back = Table.load(path)
    assert_equal(back.row_count(), 2)
    assert_equal(back.row(0).string("x"), "")


def _names(t: Table) raises -> List[String]:
    var names = List[String]()
    for ref row in t.rows():
        names.append(row.string("name"))
    return names^


def test_find_row_index() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    assert_equal(t.find_row_index("name", "Bob").value(), 1)
    assert_equal(t.find_row_index("score", "95").value(), 1)  # the first match
    assert_equal(t.find_row_index(0, "Cy").value(), 2)
    assert_false(t.find_row_index("name", "Dee"))
    with assert_raises(contains='Table.find_row_index: no column "time"'):
        _ = t.find_row_index("time", "1")


def test_find_row_index_on_an_empty_table_still_checks_the_column() raises -> (
    None
):
    var t = Table(["name"])
    assert_false(t.find_row_index("name", "Ada"))
    with assert_raises(contains='Table.find_row_index: no column "time"'):
        _ = t.find_row_index("time", "1")
    with assert_raises(
        contains=(
            "Table.find_row_indices: column index must be 0 or more and less"
            " than 1, got 1"
        )
    ):
        _ = t.find_row_indices(1, "1")


def test_find_row_indices() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    assert_equal(t.find_row_indices("score", "95"), [1, 2])
    assert_equal(len(t.find_row_indices("score", "1")), 0)


def test_sort_is_numeric_when_the_column_is() raises -> None:
    var t = Table.parse("name,score\na,9\nb,10\nc,-1.5\n")
    t.sort("score")
    assert_equal(_names(t), ["c", "a", "b"])


def test_sort_is_by_text_when_any_cell_is_not_a_number() raises -> None:
    var t = Table.parse("name,score\na,9\nb,10\nc,n/a\n")
    t.sort("score")
    assert_equal(_names(t), ["b", "a", "c"])


def test_sort_is_stable_both_ways() raises -> None:
    var t = Table.parse("name,score\na,2\nb,1\nc,2\nd,1\ne,3\nf,2\n")
    t.sort("score")
    assert_equal(_names(t), ["b", "d", "a", "c", "f", "e"])
    t.sort("score", descending=True)
    assert_equal(_names(t), ["e", "a", "c", "f", "b", "d"])


def test_sort_descending_for_a_leaderboard() raises -> None:
    var t = Table.load(FIXTURES + "scores.csv")
    t.sort("score", descending=True)
    assert_equal(_names(t), ["Ada", "Bob", "Cy"])
    t.sort(0, descending=True)
    assert_equal(_names(t), ["Cy", "Bob", "Ada"])


def test_sort_handles_empty_and_single_row_tables() raises -> None:
    var t = Table(["name"])
    t.sort("name")
    t.add_row(["a"])
    t.sort("name")
    assert_equal(_names(t), ["a"])
    with assert_raises(contains='Table.sort: no column "x"'):
        t.sort("x")


def test_a_parse_from_another_layout_is_refused() raises -> None:
    # The library parses, and refuses a program whose `Table` is laid out
    # differently from its own rather than write one.
    var text = String("a,b")
    var separator = String(",")
    var table = Slot(Optional[Table]())
    var error = Slot(String())
    var ok = entry[_ReadTable, "create_table_parse"]()(
        address(text),
        True,
        address(separator),
        table.address(),
        layout_of[Table]() + 1,
        error.address(),
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    assert_false(Bool(table^.take()))
    _ = text^
    _ = separator^


def test_a_save_from_another_layout_is_refused() raises -> None:
    var table = Table(["a"])
    var path = String("/nonexistent/a.csv")
    var separator = String(",")
    var error = Slot(String())
    var ok = entry[_SaveTable, "create_table_save"]()(
        address(table),
        address(path),
        address(separator),
        layout_of[Table]() + 1,
        error.address(),
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    _ = table^
    _ = path^
    _ = separator^


def test_add_column_is_empty_in_a_row_wider_than_the_header() raises -> None:
    var t = Table.parse("a,b\n1,2,extra\n3\n")
    t.add_column("c")
    assert_equal(t.row(0).string("c"), "")
    assert_equal(t.row(0).string("b"), "2")
    assert_equal(t.row(0).string(3), "extra")  # kept, past the columns
    assert_equal(t.row(1).string("c"), "")


def test_sort_puts_nan_last_both_ways() raises -> None:
    var t = Table.parse("name,score\na,10\nb,nan\nc,9\nd,NaN\ne,-1\nf,inf\n")
    t.sort("score")
    assert_equal(_names(t), ["e", "c", "a", "f", "b", "d"])
    t.sort("score", descending=True)
    assert_equal(_names(t), ["f", "a", "c", "e", "b", "d"])


def test_rows_survive_saving_without_columns() raises -> None:
    var path = _scratch("no_columns.csv")
    var t = Table.parse("a\n1\n2\n")
    t.remove_column("a")
    t.save(path)
    var back = Table.load(path)
    assert_equal(back.row_count(), 2)
    assert_equal(back.columns(), [""])
    var bare = Table.parse("1\n2\n", header=False)
    bare.remove_column(0)
    bare.save(path)
    assert_equal(Table.load(path, header=False).row_count(), 2)
    Table(List[String]()).save(path)
    assert_equal(Table.load(path).column_count(), 0)


def test_large_floats_are_set_exactly() raises -> None:
    var t = Table(["x"])
    ref row = t.add_row()
    for x in [386785447647336768.0, -30474152306302148.0, 1.0e300]:
        row.set("x", x)
        assert_equal(row.float("x"), x)


def test_a_whole_float_reads_as_an_int() raises -> None:
    var t = Table(["x"])
    ref row = t.add_row()
    row.set("x", 1200.0)
    assert_equal(row.int("x"), 1200)
    row.set("x", -3.0e10)
    assert_equal(row.int("x"), -30000000000)
    row.set("x", " 3e2 ")
    assert_equal(row.int(0), 300)
    row.set("x", "9007199254740993")  # beyond a float's whole numbers
    assert_equal(row.int("x"), 9007199254740993)
    row.set("x", "-9223372036854775808.0")
    assert_equal(row.int("x"), Int.min)
    for bad in ["1.5", "nan", "inf", ""]:
        row.set("x", String(bad))
        with assert_raises(contains="must hold a whole number, got"):
            _ = row.int("x")
    for big in ["1e30", "9223372036854775808.0", "99999999999999999999"]:
        row.set("x", String(big))
        with assert_raises(contains="must hold a number that fits in an Int"):
            _ = row.int("x")


def test_a_bad_cell_names_its_file_and_line() raises -> None:
    var path = _scratch("bad_cell.csv")
    with open(path, "w") as f:
        f.write('name,hp\nbat,3\n\n"two\nlines",4\nslime,many\n')
    var t = Table.load(path)
    t.sort("name", descending=True)  # the line goes with its row
    with assert_raises(
        contains=String(
            'TableRow.int: column "hp" must hold a whole number, got "many": ',
            path,
            ":6",
        )
    ):
        for ref row in t.rows():
            _ = row.int("hp")
    with assert_raises(contains=String('no column "speed": ', path)):
        _ = t.row(0).int("speed")
    var parsed = Table.parse("1\nx\n", header=False)
    with assert_raises(contains='must hold a number, got "x": <input>:2'):
        _ = parsed.row(1).float(0)
    parsed.add_row(["y"])
    try:
        _ = parsed.row(2).float(0)
        raise Error("no error")
    except e:
        assert_equal(
            String(e),
            'TableRow.float: column "0" must hold a number, got "y": <input>',
        )


def test_every_kind_of_number_is_stored() raises -> None:
    var t = Table(["a", "b", "c", "d", "e", "f"])
    var channel = UInt8(200)
    var small = Float32(0.1)
    var count = 3
    t.add_row("Ada", 120, 2.5, True, channel, small)
    ref row = t.row(0)
    assert_equal(row.string("a"), "Ada")
    assert_equal(row.int("b"), 120)
    assert_equal(row.string("c"), "2.5")
    assert_equal(row.string("d"), "true")
    assert_equal(row.string("e"), "200")
    assert_equal(row.string("f"), "0.1")
    row.set("a", channel)
    row.set("b", Float32(1.0) / 3)
    row.set("c", count)
    assert_equal(row.int("a"), 200)
    assert_equal(Float32(row.float("b")), Float32(1.0) / 3)
    assert_equal(row.string("c"), "3")


def test_add_row_of_values_checks_the_width() raises -> None:
    var t = Table(["name", "score"])
    with assert_raises(
        contains="Table.add_row: the row must hold 2 cells, got 1"
    ):
        t.add_row("Ada")
    var bare = Table.parse("1\n", header=False)
    bare.add_row("x", 2)
    assert_equal(bare.column_count(), 2)


def test_find_compares_numbers_and_bools_by_value() raises -> None:
    var t = Table.parse("id,x,on\na,1.50,TRUE\n120,120.0,0\nn/a, 120 ,1\n")
    assert_equal(t.find_row_index("x", 120).value(), 1)
    assert_equal(t.find_row_index("x", 1.5).value(), 0)
    assert_equal(t.find_row_index("x", Float32(1.5)).value(), 0)
    assert_equal(t.find_row_indices("x", 120), [1, 2])
    assert_equal(t.find_row_indices(1, UInt8(120)), [1, 2])
    assert_equal(t.find_row_index("id", 120).value(), 1)
    assert_equal(t.find_row_indices("on", True), [0, 2])
    assert_false(t.find_row_index("x", "120"))  # text is compared exactly
    assert_false(t.find_row_index("x", 121))
    assert_false(t.find_row_index("x", Float64.max * 0 * Float64.max * 2))


def test_a_missing_cell_reads_as_the_default() raises -> None:
    var t = Table.parse("name,hp,speed,boss\nbat,3,1.5,true\n , ,\nx,many\n")
    ref full = t.row(0)
    assert_equal(full.int("hp", default=9), 3)
    assert_equal(full.float("speed", default=9), 1.5)
    assert_true(full.bool("boss", default=False))
    assert_equal(full.string("name", default="?"), "bat")
    ref blank = t.row(1)  # blank cells, and one the line left out
    assert_equal(blank.int("hp", default=9), 9)
    assert_equal(blank.float("speed", default=0.5), 0.5)
    assert_true(blank.bool("boss", default=True))
    assert_equal(blank.string("name", default="?"), "?")
    assert_equal(blank.string("name"), " ")
    assert_equal(full.int("armour", default=2), 2)  # no such column
    assert_equal(full.int(1, default=2), 3)
    assert_equal(full.int(4, default=2), 2)
    with assert_raises(contains='column "hp" must hold a whole number, got ""'):
        _ = Table.parse("hp,x\n,1\n").row(0).int("hp")
    with assert_raises(contains='must hold a whole number, got "many"'):
        _ = t.row(2).int("hp", default=2)
    with assert_raises(contains="column index must be 0 or more"):
        _ = full.int(-1, default=2)
    with assert_raises(contains="in a table without a header"):
        _ = Table.parse("1\n", header=False).row(0).int("hp", default=2)


def test_a_table_and_its_rows_print_as_csv() raises -> None:
    var t = Table(["name", "note"])
    t.add_row("Ada", 'a "b", c')
    t.add_row(["Bob", ""])
    _ = t.add_row()
    var text = 'name,note\nAda,"a ""b"", c"\nBob,\n,'
    assert_equal(String(t), text)
    assert_equal(t.format(), text)
    assert_equal(String(t.row(0)), 'Ada,"a ""b"", c"')
    assert_equal(String(t.row(2)), ",")
    assert_equal(Table.parse(t.format()).format(), text)
    assert_equal(Table.parse("a,b\n1,2\n").format(separator="\t"), "a\tb\n1\t2")
    var lone = Table(["x"])
    _ = lone.add_row()
    assert_equal(String(lone), 'x\n""')
    assert_equal(String(Table(List[String]())), "")


def test_cells_reads_a_whole_row() raises -> None:
    var t = Table.parse("a,b,c\n1,2\n1,2,3,4\n")
    assert_equal(t.row(0).cells(), ["1", "2", ""])
    assert_equal(t.row(1).cells(), ["1", "2", "3", "4"])
    var other = Table(["x", "y", "z"])
    other.add_row(t.row(0).cells())
    assert_equal(other.format(), "x,y,z\n1,2,")


def test_a_repeated_column_name_raises() raises -> None:
    var path = _scratch("repeated.csv")
    with open(path, "w") as f:
        f.write("\nhp,name,hp\n1,a,2\n")
    with assert_raises(
        contains=String('Table.load: repeated column name "hp": ', path, ":2")
    ):
        _ = Table.load(path)
    with assert_raises(
        contains='Table.parse: repeated column name "a": <input>:1'
    ):
        _ = Table.parse("a,b,a\n")
    assert_equal(Table.load(path, header=False).row_count(), 2)
    # Columns without a name, as spreadsheets save empty ones.
    var blank = Table.parse("a,,\n1,2,3\n")
    assert_equal(blank.row(0).int(2), 3)


def test_a_cell_that_can_be_read_by_index_can_be_set() raises -> None:
    var t = Table.parse("a,b\n1,2,extra\n3\n")
    t.row(0).set(2, "more")
    assert_equal(t.row(0).string(2), "more")
    for column in [2, 3]:
        with assert_raises(contains="TableRow.string: column index must be"):
            _ = t.row(1).string(column)
        with assert_raises(contains="TableRow.set: column index must be"):
            t.row(1).set(column, 1)
    var bare = Table.parse("1\n2,3\n", header=False)
    bare.row(0).set(1, 5)
    assert_equal(bare.row(0).int(1), 5)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
