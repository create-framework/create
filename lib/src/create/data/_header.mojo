"""`_Header`: a table's column names, shared by a `Table` and its rows."""

from ._text import _place


@fieldwise_init
struct _Header(Copyable, Movable):
    """A table's column names, shared by the table and every row.

    `named` is False for a table loaded with `header=False`: its columns are
    reached by index only, and `names` holds one empty string per column.
    `source` is the file the table was loaded from, `<input>` for one parsed
    from text, or empty for one the program built.
    """

    var names: List[String]
    var named: Bool
    var source: String

    def index(self, column: String) raises -> Int:
        """The index of the named column; raises if there is none."""
        if case .some(index) = self.find(column):
            return index
        raise Error('no column "', column, '"', _place(self.source))

    def find(self, column: String) raises -> Optional[Int]:
        """The index of the named column, or `None` if there is none. Raises
        for a table without a header, where no name can be found."""
        if not self.named:
            raise Error(
                'cannot find column "',
                column,
                '" in a table without a header',
                _place(self.source),
            )
        for i in range(len(self.names)):
            if self.names[i] == column:
                return i
        return None

    def checked(self, column: Int) raises -> Int:
        """`column` itself if the header has it; raises otherwise."""
        return _check_column_index(column, len(self.names))


def _check_column_index(column: Int, count: Int) raises -> Int:
    if column < 0 or column >= count:
        raise Error(
            "column index must be 0 or more and less than ",
            count,
            ", got ",
            column,
        )
    return column
