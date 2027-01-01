from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location

from create._native import Slot, address, check, entry, layout_of
from create._path import _caller_relative, _read_text_file, _write_text_file
from create._stop import _stop

from ._header import _Header
from ._record import _write_record
from ._text import _place
from .table_row import TableRow
from .text_value import TextValue


comptime _ReadTable = def(Int, Bool, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_table_load` and `create_table_parse`: the address of the
resolved path or of the text, whether the first line is the header, the
separator's address, the address of the `Optional[Table]` to read into,
the program's `_TABLE_LAYOUT`, and the address of the error `String`;
`False`, having written the error, if the file can't be read, the text
doesn't parse, or the layouts differ."""

comptime _SaveTable = def(Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_table_save`: the `Table`'s address, the resolved path's and the
separator's, the program's `_TABLE_LAYOUT`, and the address of the
error `String`; `False`, having written the error, if the file can't be
written or the layouts differ."""

comptime _TABLE_LAYOUT = layout_of[Table, _Header, TableRow]()
"""The sizes of `Table`, of the header it shares, and of a row, as one number:
the program passes it to the library, which refuses a value laid out differently
from its own."""


@fieldwise_init
struct _Record(Copyable, Movable):
    """One line of a delimited file, split into cells."""

    var cells: List[String]
    var line: Int
    """The line the record starts on: one with a line break inside quotes
    takes up several."""


struct Table(Copyable, Movable, Writable):
    """Rows of text cells read from CSV or TSV, like Processing's `Table`.

    The first line names the columns unless loaded with `header=False`.
    Rows are handed out by reference, so reading a cell copies nothing:

    ```mojo
    var scores = Table.load("scores.csv")
    var best = scores.row(0).string("name")
    for ref row in scores.rows():
        total += row.int("score")
    ```

    Prints as CSV text, the header line first.
    """

    var _header: ArcPointer[_Header]
    var _rows: List[TableRow]

    def __init__(
        out self,
        *,
        var _records: List[_Record],
        _has_header: Bool,
        var _source: String,
    ):
        var records = _records^
        var header = _has_header
        var names: List[String]
        var start = 0
        if header and len(records) > 0:
            names = records[0].cells.copy()
            start = 1
        else:
            var width = 0
            for record in records:
                width = max(width, len(record.cells))
            names = List[String](length=width, fill="")
        self._header = ArcPointer(_Header(names^, header, _source^))
        self._rows = List[TableRow](capacity=len(records) - start)
        for i in range(start, len(records)):
            self._rows.append(
                TableRow(
                    _cells=records[i].cells.copy(),
                    _header=self._header,
                    _line=records[i].line,
                )
            )

    @always_inline
    def __init__(out self, var columns: List[String]):
        """An empty table with these column names, to fill with `add_row`.
        The program stops if a name other than an empty one repeats."""
        if case .some(repeated) = _repeated_name(columns):
            _stop(
                "Table",
                String(
                    'columns must not repeat a name, got "', repeated, '" twice'
                ),
                call_location(),
            )
        self._header = ArcPointer(_Header(columns^, True, ""))
        self._rows = []

    @staticmethod
    @always_inline
    def load(
        path: String,
        *,
        header: Bool = True,
        separator: Optional[String] = None,
    ) raises -> Table:
        """Load a CSV or TSV file.

        The separator is a tab for a `.tsv` or `.tab` file and a comma
        otherwise, unless `separator` names one. Quoted fields may hold
        separators, newlines, and doubled quotes, as RFC 4180 has it. The
        program stops if the separator is longer or shorter than one byte.

        Raises if two columns have the same name, since a name could only
        ever reach the first. Columns with an empty name may repeat, as
        spreadsheets often save them, and are reached by index.

        A relative `path` is resolved against the directory of the calling
        source file, not the working directory, as `Image.load`'s is.
        """
        var resolved = _caller_relative(path)
        var selected = _separator_for(resolved, separator)
        _check_separator("Table.load", selected, call_location())
        # The library reads and parses the file, which a program would
        # otherwise compile.
        var table = Slot(Optional[Table]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadTable, "create_table_load"]()(
                address(resolved),
                header,
                address(selected),
                table.address(),
                _TABLE_LAYOUT,
                error.address(),
            )
            # Passed by address only, so kept alive past the call by hand.
            _ = resolved^
            _ = selected^
            check(ok, error^)
        except e:
            raise Error("Table.load: ", e)
        var loaded = table^.take()
        return loaded.take()

    @staticmethod
    def _load(path: String, header: Bool, separator: String) raises -> Table:
        """`load`, from a path already resolved: the library's half."""
        var records = _parse_delimited(_read_text_file(path), separator, path)
        if header:
            _check_header(records, path)
        return Table(
            _records=records^,
            _has_header=header,
            _source=path,
        )

    @staticmethod
    @always_inline
    def parse(
        text: String, *, header: Bool = True, separator: String = ","
    ) raises -> Table:
        """Parse CSV or TSV text already in memory. Raises for a repeated
        column name, as `load` does. The program stops if `separator` is
        longer or shorter than one byte."""
        _check_separator("Table.parse", separator, call_location())
        var table = Slot(Optional[Table]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadTable, "create_table_parse"]()(
                address(text),
                header,
                address(separator),
                table.address(),
                _TABLE_LAYOUT,
                error.address(),
            )
            check(ok, error^)
        except e:
            raise Error("Table.parse: ", e)
        var parsed = table^.take()
        return parsed.take()

    @staticmethod
    def _parse_here(
        text: String, header: Bool, separator: String
    ) raises -> Table:
        """`parse`, without the call's subject: the library's half."""
        var records = _parse_delimited(text, separator, "<input>")
        if header:
            _check_header(records, "<input>")
        return Table(
            _records=records^,
            _has_header=header,
            _source="<input>",
        )

    def row_count(self) -> Int:
        """The number of rows, the header line not counted."""
        return len(self._rows)

    def column_count(self) -> Int:
        """The number of columns: the header's, or the widest row's."""
        return len(self._header[].names)

    def columns(self) -> List[String]:
        """The column names, or an empty list for a table with no header."""
        if not self._header[].named:
            return []
        return self._header[].names.copy()

    def has_column(self, name: String) -> Bool:
        """Whether a column has this name."""
        return self._header[].named and name in self._header[].names

    def row(ref self, index: Int) raises -> ref[self._rows[0]] TableRow:
        """Row `index`, from 0 to `row_count() - 1`, by reference. An
        index outside that range raises."""
        self._check_row("Table.row", index)
        return self._rows[index]

    def rows(ref self) -> Span[TableRow, origin_of(self._rows[0])]:
        """Every row, in order, by reference: `for ref row in t.rows()`.

        Rows can be edited through it but not added or removed; that is
        `add_row` and `remove_row`.
        """
        return Span(self._rows)

    def add_row(mut self) -> ref[self._rows[0]] TableRow:
        """Append an empty row and return it, to fill with `set`.

        ```mojo
        ref row = scores.add_row()
        row.set("name", "Ada")
        row.set("score", 120)
        ```
        """
        self._rows.append(TableRow(_cells=[], _header=self._header))
        return self._rows[len(self._rows) - 1]

    def add_row(mut self, *cells: TextValue) raises:
        """Append a row of strings, numbers, and bools, one per column in
        order: `scores.add_row("Ada", 120)`.

        A table with a header takes exactly one cell per column; one without
        grows to fit a longer row.
        """
        var texts = List[String](capacity=len(cells))
        for cell in cells:
            texts.append(String(cell))
        self.add_row(texts^)

    def add_row(mut self, var cells: List[String]) raises:
        """Append a row from a list of texts, one per column in order.

        A table with a header takes exactly one cell per column; one without
        grows to fit a longer row.
        """
        var columns = len(self._header[].names)
        if self._header[].named and len(cells) != columns:
            raise Error(
                "Table.add_row: the row must hold ",
                columns,
                " cells, got ",
                len(cells),
            )
        if len(cells) > columns:
            var header = self._header[].copy()
            header.names.resize(len(cells), "")
            self._replace_header(header^)
        self._rows.append(TableRow(_cells=cells^, _header=self._header))

    def add_column(mut self, name: String) raises:
        """Append a column, empty in every row. The cells of a row with more
        of them than the table has columns move right by one."""
        var header = self._header[].copy()
        if not header.named:
            raise Error(
                (
                    "Table.add_column: the table needs a header to name the"
                    ' column, got "'
                ),
                name,
                '"',
            )
        if name in header.names:
            raise Error(
                'Table.add_column: column already exists, got "', name, '"'
            )
        var index = len(header.names)
        header.names.append(name)
        self._replace_header(header^)
        # A row wider than the header has a cell here already, which would
        # show under the new name.
        for ref row in self._rows:
            if len(row._cells) > index:
                row._cells.insert(index, "")

    def remove_column(mut self, name: String) raises:
        """Remove the named column from the header and every row; the
        columns after it move left by one."""
        try:
            self._remove_column(self._header[].index(name))
        except e:
            raise Error("Table.remove_column: ", e)

    def remove_column(mut self, index: Int) raises:
        """Remove column `index`, from 0, as the named form."""
        try:
            self._remove_column(self._header[].checked(index))
        except e:
            raise Error("Table.remove_column: ", e)

    def _remove_column(mut self, index: Int):
        var header = self._header[].copy()
        _ = header.names.pop(index)
        self._replace_header(header^)
        for ref row in self._rows:
            if index < len(row._cells):
                _ = row._cells.pop(index)

    def remove_row(mut self, index: Int) raises:
        """Remove row `index`; the rows after it move up by one."""
        self._check_row("Table.remove_row", index)
        _ = self._rows.pop(index)

    def _check_row(self, subject: StaticString, index: Int) raises:
        if index < 0 or index >= len(self._rows):
            raise Error(
                subject,
                ": row index must be 0 or more and less than ",
                len(self._rows),
                ", got ",
                index,
            )

    def find_row_index(
        self, column: String, value: TextValue
    ) raises -> Optional[Int]:
        """The index of the first row whose cell in the named column holds
        `value`, or `None`; `row(index)` reaches it by reference.

        A string is compared with the cell's text, exactly. A number or a
        bool is compared with what the cell reads as, so 120 finds `120` and
        `120.0`.

        An index rather than the row, since there is no optional reference:
        `ref row = t.row(t.find_row_index("name", "Ada").value())`."""
        try:
            return self._find_row_index(self._header[].index(column), value)
        except e:
            raise Error("Table.find_row_index: ", e)

    def find_row_index(
        self, column: Int, value: TextValue
    ) raises -> Optional[Int]:
        """The index of the first row whose cell in column `column`, from 0,
        holds `value`, or `None`, as the named form."""
        try:
            return self._find_row_index(self._header[].checked(column), value)
        except e:
            raise Error("Table.find_row_index: ", e)

    def find_row_indices(
        self, column: String, value: TextValue
    ) raises -> List[Int]:
        """The indices of every row whose cell in the named column holds
        `value`, in order, compared as `find_row_index` does."""
        try:
            return self._find_row_indices(self._header[].index(column), value)
        except e:
            raise Error("Table.find_row_indices: ", e)

    def find_row_indices(
        self, column: Int, value: TextValue
    ) raises -> List[Int]:
        """The indices of every row whose cell in column `column`, from 0,
        holds `value`, in order, as the named form."""
        try:
            return self._find_row_indices(self._header[].checked(column), value)
        except e:
            raise Error("Table.find_row_indices: ", e)

    def sort(mut self, column: String, *, descending: Bool = False) raises:
        """Order the rows by the named column, smallest first.

        By number when every cell in the column is one, so `"10"` follows
        `"9"`; by text otherwise. Stable: rows that tie keep their order. A
        `nan` cell counts as a number, and goes last either way.
        """
        try:
            self._sort(self._header[].index(column), descending)
        except e:
            raise Error("Table.sort: ", e)

    def sort(mut self, column: Int, *, descending: Bool = False) raises:
        """Order the rows by column `column`, from 0, as the named form."""
        try:
            self._sort(self._header[].checked(column), descending)
        except e:
            raise Error("Table.sort: ", e)

    def _find_row_index(self, index: Int, value: TextValue) -> Optional[Int]:
        for i in range(len(self._rows)):
            if value._matches(self._rows[i]._cell(index)):
                return i
        return None

    def _find_row_indices(self, index: Int, value: TextValue) -> List[Int]:
        var found = List[Int]()
        for i in range(len(self._rows)):
            if value._matches(self._rows[i]._cell(index)):
                found.append(i)
        return found^

    def _sort(mut self, index: Int, descending: Bool):
        var numbers = List[Float64](capacity=len(self._rows))
        var texts = List[String](capacity=len(self._rows))
        var numeric = True
        for ref row in self._rows:
            var text = row._cell(index)
            if numeric:
                try:
                    numbers.append(atof(text.strip()))
                except:
                    numeric = False
            texts.append(text^)
        var order = _stable_order(
            numbers, descending
        ) if numeric else _stable_order(texts, descending)
        # `order[k]` is the row that belongs at `k`. Each cycle of the
        # permutation is followed, swapping a row into place at each step, so
        # no row is copied.
        var placed = List[Bool](length=len(order), fill=False)
        for start in range(len(order)):
            var k = start
            while not placed[k]:
                placed[k] = True
                var source = order[k]
                if source == start:
                    break
                self._rows.swap_elements(k, source)
                k = source

    @always_inline
    def save(self, path: String, *, separator: Optional[String] = None) raises:
        """Write the table as CSV or TSV, the header line first.

        The separator follows `load`'s rule, including its one-byte limit. A
        field is quoted only when it holds the separator, a quote, or a line
        break, so a file `load` read is written back as it was. A table left
        with rows but no columns loads back with one column, named `""`,
        since a file can't hold a row of no cells. A relative `path` is
        resolved against the directory of the calling source file, as
        `load`'s is.
        """
        var resolved = _caller_relative(path)
        var selected = _separator_for(resolved, separator)
        _check_separator("Table.save", selected, call_location())
        var error = Slot(String())
        try:
            var ok = entry[_SaveTable, "create_table_save"]()(
                address(self),
                address(resolved),
                address(selected),
                _TABLE_LAYOUT,
                error.address(),
            )
            # Passed by address only, so kept alive past the call by hand.
            _ = resolved^
            _ = selected^
            check(ok, error^)
        except e:
            raise Error("Table.save: ", e)

    def _save(self, path: String, separator: String) raises:
        """`save`, to a path already resolved: the library's half."""
        _write_text_file(path, self._format(separator))

    @always_inline
    def format(self, *, separator: String = ",") -> String:
        """The table as CSV text, or TSV with `separator="\t"`, as `save`
        writes it, without the line break at the end. `parse` reads it back.

        The program stops if `separator` is longer or shorter than one byte.
        """
        _check_separator("Table.format", separator, call_location())
        return String(self._format(separator).removesuffix("\n"))

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self._format(",").removesuffix("\n"))

    def _format(self, separator: String) -> String:
        var out = String()
        var width = len(self._header[].names)
        if self._header[].named and (width > 0 or len(self._rows) > 0):
            _write_record(out, self._header[].names, width, separator)
        for ref row in self._rows:
            _write_record(out, row._cells, width, separator)
        return out^

    def _replace_header(mut self, var header: _Header):
        """Point the table and every row at a new header.

        A header is never edited in place: a copied table shares it.
        """
        self._header = ArcPointer(header^)
        for ref row in self._rows:
            row._header = self._header


def _check_header(records: List[_Record], source: String) raises:
    """Raise if the first record, the header, repeats a column name."""
    if len(records) == 0:
        return
    if case .some(repeated) = _repeated_name(records[0].cells):
        raise Error(
            'repeated column name "',
            repeated,
            '"',
            _place(source, records[0].line),
        )


def _repeated_name(names: List[String]) -> Optional[String]:
    """The first name that an earlier column has too, if any. Empty names
    don't count: they name nothing."""
    for i in range(len(names)):
        if not names[i]:
            continue
        for j in range(i):
            if names[j] == names[i]:
                return names[i]
    return None


def _stable_order[
    T: Copyable & Comparable
](keys: List[T], descending: Bool) -> List[Int]:
    """The indices of `keys` in sorted order, ties in their original order.

    A bottom-up merge sort: a merge takes from the left run unless the right
    one is strictly first, which is what keeps ties in place either way.
    """
    var n = len(keys)
    var order = List[Int](capacity=n)
    for i in range(n):
        order.append(i)
    var scratch = order.copy()
    var width = 1
    while width < n:
        var start = 0
        while start < n:
            var middle = min(start + width, n)
            var end = min(start + 2 * width, n)
            var left = start
            var right = middle
            for slot in range(start, end):
                var take_right = right < end and (
                    left >= middle
                    or _precedes(
                        keys[order[right]], keys[order[left]], descending
                    )
                )
                if take_right:
                    scratch[slot] = order[right]
                    right += 1
                else:
                    scratch[slot] = order[left]
                    left += 1
            start = end
        swap(order, scratch)
        width *= 2
    return order^


def _precedes[T: Comparable](a: T, b: T, descending: Bool) -> Bool:
    """Whether `a` sorts strictly before `b`. NaN, the only value not equal to
    itself, sorts after every other in both directions: left to `<`, it would
    tie with them all and leave the rest out of order."""
    if a > b if descending else a < b:
        return True
    return b != b and a == a


def _separator_for(path: String, separator: Optional[String]) -> String:
    """`separator` if given, else a tab for a `.tsv` or `.tab` path and a
    comma otherwise."""
    if separator:
        return separator.value()
    return "\t" if _is_tsv(path) else ","


@always_inline
def _check_separator(
    subject: StaticString, separator: String, at: SourceLocation
):
    if separator.byte_length() != 1:
        _stop(
            subject,
            String(
                'separator must be a single-byte character, got "',
                separator,
                '"',
            ),
            at,
        )


def _is_tsv(path: String) -> Bool:
    var lowered = path.lower()
    return lowered.endswith(".tsv") or lowered.endswith(".tab")


def _parse_delimited(
    text: String, separator: String, source: String
) raises -> List[_Record]:
    """Split delimited text into records of fields.

    Blank lines are skipped. A field opening with a quote runs to the
    matching quote, taking separators and newlines literally and `""` as
    one quote; a quote anywhere else is an ordinary character. Errors name
    `source:line:column`.
    """
    var sep = separator.as_bytes()[0]
    comptime QUOTE = UInt8(ord('"'))
    comptime NEWLINE = UInt8(ord("\n"))
    comptime RETURN = UInt8(ord("\r"))

    var bytes = text.as_bytes()
    var n = len(bytes)
    var i = 0
    if n >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF:
        i = 3

    var records = List[_Record]()
    var record = List[String]()
    var field = List[UInt8]()
    var line = 1
    var line_start = i
    var record_line = line

    while i < n:
        if len(record) == 0 and len(field) == 0:
            record_line = line
        var at_field_start = len(field) == 0
        var c = bytes[i]
        if c == QUOTE and at_field_start:
            var open_line = line
            var open_column = i - line_start + 1
            i += 1
            while True:
                if i >= n:
                    raise Error(
                        "unterminated quote: ",
                        source,
                        ":",
                        open_line,
                        ":",
                        open_column,
                    )
                var q = bytes[i]
                if q == QUOTE:
                    if i + 1 < n and bytes[i + 1] == QUOTE:
                        field.append(QUOTE)
                        i += 2
                        continue
                    i += 1
                    break
                if q == NEWLINE:
                    line += 1
                    line_start = i + 1
                field.append(q)
                i += 1
            if (
                i < n
                and bytes[i] != sep
                and bytes[i] != NEWLINE
                and bytes[i] != RETURN
            ):
                raise Error(
                    "expected a separator after the closing quote: ",
                    source,
                    ":",
                    line,
                    ":",
                    i - line_start + 1,
                )
            # A quoted empty field must still count as a field.
            record.append(String(unsafe_from_utf8=field))
            field.clear()
            if i < n and bytes[i] == sep:
                i += 1
                if i >= n or bytes[i] == NEWLINE or bytes[i] == RETURN:
                    record.append("")
            continue
        if c == sep:
            record.append(String(unsafe_from_utf8=field))
            field.clear()
            i += 1
            if i >= n or bytes[i] == NEWLINE or bytes[i] == RETURN:
                record.append("")
            continue
        if c == NEWLINE or c == RETURN:
            if len(field) > 0:
                record.append(String(unsafe_from_utf8=field))
                field.clear()
            if len(record) > 0:
                records.append(_Record(record^, record_line))
                record = List[String]()
            i += 1
            if c == RETURN and i < n and bytes[i] == NEWLINE:
                i += 1
            line += 1
            line_start = i
            continue
        field.append(c)
        i += 1

    if len(field) > 0:
        record.append(String(unsafe_from_utf8=field))
    if len(record) > 0:
        records.append(_Record(record^, record_line))
    return records^
