"""`TableRow`: one row of a `Table`."""

from std.memory import ArcPointer

from create.math import OptionalNumber

from ._header import _Header, _check_column_index
from ._record import _write_record
from ._text import _place, _text_bool, _text_float, _text_int
from .text_value import TextValue


struct TableRow(Copyable, Movable, Writable):
    """One row of a `Table`, its cells reached by column name or index.

    Cells are kept as the text the file held and parsed on read, so a row
    loads and saves without losing anything. A row shorter than the table
    reads its missing cells as empty. A cell that can't be read as the type
    asked for raises an error naming its column, and the file and line its row
    was loaded from. Prints as a line of CSV.

    ```mojo
    for ref row in scores.rows():
        canvas.text(row.string("name"), (0, y))
        var points = row.float("score")
    ```
    """

    var _cells: List[String]
    var _header: ArcPointer[_Header]
    var _line: Int
    """The line the row starts on in the header's `source`, or 0 for a row
    the program added."""

    def __init__(
        out self,
        *,
        var _cells: List[String],
        _header: ArcPointer[_Header],
        _line: Int = 0,
    ):
        self._cells = _cells^
        self._header = _header
        self._line = _line

    def cells(self) -> List[String]:
        """Every cell, as written, in the order of the columns; one the row
        is missing is empty. To copy a row into another table with the same
        columns: `other.add_row(row.cells())`."""
        var cells = self._cells.copy()
        while len(cells) < len(self._header[].names):
            cells.append("")
        return cells^

    def string(
        self, column: String, *, default: Optional[String] = None
    ) raises -> String:
        """The cell in the named column, as written.

        With a `default`, a blank cell, or a column the table doesn't have,
        reads as the default instead."""
        try:
            if default and self._is_missing(column):
                return default.value()
            return self._cell(self._header[].index(column))
        except e:
            raise Error("TableRow.string: ", e)

    def string(
        self, column: Int, *, default: Optional[String] = None
    ) raises -> String:
        """The cell in column `column`, from 0, as written, as the named
        form."""
        try:
            if default and self._is_missing(column):
                return default.value()
            return self._cell(self._checked_index(column))
        except e:
            raise Error("TableRow.string: ", e)

    def float(
        self, column: String, *, default: OptionalNumber = None
    ) raises -> Float64:
        """The cell in the named column, parsed as a number.

        With a `default`, a blank cell, or a column the table doesn't have,
        reads as the default instead; any other text still raises."""
        try:
            if default and self._is_missing(column):
                return default.value()
            return self._float(self._header[].index(column), column)
        except e:
            raise Error("TableRow.float: ", e)

    def float(
        self, column: Int, *, default: OptionalNumber = None
    ) raises -> Float64:
        """The cell in column `column`, from 0, parsed as a number, as the named
        form."""
        try:
            if default and self._is_missing(column):
                return default.value()
            return self._float(self._checked_index(column), String(column))
        except e:
            raise Error("TableRow.float: ", e)

    def int(
        self, column: String, *, default: Optional[Int] = None
    ) raises -> Int:
        """The cell in the named column, parsed as a whole number. One
        written as a float, such as `3.0` or `3e2`, is whole too, and one
        with a fraction, such as `1.5`, raises.

        With a `default`, a blank cell, or a column the table doesn't have,
        reads as the default instead; any other text still raises."""
        try:
            if default and self._is_missing(column):
                return default.value()
            return self._int(self._header[].index(column), column)
        except e:
            raise Error("TableRow.int: ", e)

    def int(self, column: Int, *, default: Optional[Int] = None) raises -> Int:
        """The cell in column `column`, from 0, parsed as a whole number, as the named
        form."""
        try:
            if default and self._is_missing(column):
                return default.value()
            return self._int(self._checked_index(column), String(column))
        except e:
            raise Error("TableRow.int: ", e)

    def bool(
        self, column: String, *, default: Optional[Bool] = None
    ) raises -> Bool:
        """The cell in the named column as a truth value: `true` or `1`,
        `false` or `0`, case folded.

        With a `default`, a blank cell, or a column the table doesn't have,
        reads as the default instead; any other text still raises."""
        try:
            # `Bool(...)`, or the condition would become an `Optional[Bool]`
            # itself, true whenever it holds one.
            if Bool(default) and self._is_missing(column):
                return default.value()
            return self._bool(self._header[].index(column), column)
        except e:
            raise Error("TableRow.bool: ", e)

    def bool(
        self, column: Int, *, default: Optional[Bool] = None
    ) raises -> Bool:
        """The cell in column `column`, from 0, as a truth value, as the named
        form."""
        try:
            # `Bool(...)`, or the condition would become an `Optional[Bool]`
            # itself, true whenever it holds one.
            if Bool(default) and self._is_missing(column):
                return default.value()
            return self._bool(self._checked_index(column), String(column))
        except e:
            raise Error("TableRow.bool: ", e)

    def set(mut self, column: String, value: TextValue) raises:
        """Set the cell in the named column to a string, a number, or `True`
        or `False`, which is written `true` or `false`."""
        try:
            self._set(self._header[].index(column), String(value))
        except e:
            raise Error("TableRow.set: ", e)

    def set(mut self, column: Int, value: TextValue) raises:
        """Set the cell in column `column`, from 0, as the named form. Any
        cell that can be read by index can be set by it, including one past
        the table's columns in a row longer than the header."""
        try:
            self._set(self._checked_index(column), String(value))
        except e:
            raise Error("TableRow.set: ", e)

    def write_to(self, mut writer: Some[Writer]):
        var line = String()
        _write_record(line, self._cells, len(self._header[].names), ",")
        writer.write(line.removesuffix("\n"))

    def _set(mut self, index: Int, var value: String):
        while len(self._cells) <= index:
            self._cells.append("")
        self._cells[index] = value^

    def _cell(self, index: Int) -> String:
        if index < len(self._cells):
            return self._cells[index]
        return ""

    def _is_missing(self, column: String) raises -> Bool:
        """Whether there is no such column, or its cell is blank."""
        if case .some(index) = self._header[].find(column):
            return self._is_missing(index)
        return True

    def _is_missing(self, column: Int) -> Bool:
        """As the named form. An index below 0 is a mistake, not a column
        the file lacks."""
        return column >= 0 and not self._cell(column).strip()

    def _checked_index(self, column: Int) raises -> Int:
        var count = max(len(self._header[].names), len(self._cells))
        return _check_column_index(column, count)

    def _float(self, index: Int, column: String) raises -> Float64:
        try:
            return _text_float(self._cell(index))
        except e:
            raise self._misfit(column, e)

    def _int(self, index: Int, column: String) raises -> Int:
        try:
            return _text_int(self._cell(index))
        except e:
            raise self._misfit(column, e)

    def _bool(self, index: Int, column: String) raises -> Bool:
        try:
            return _text_bool(self._cell(index))
        except e:
            raise self._misfit(column, e)

    def _misfit(self, column: String, rule: Error) -> Error:
        """The error for a cell that breaks `rule`, naming its column and
        the line the row was loaded from."""
        return Error(
            'column "',
            column,
            '" ',
            rule,
            _place(self._header[].source, self._line),
        )
