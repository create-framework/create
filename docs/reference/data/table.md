# Table

```mojo
struct Table
```

Rows of text cells read from CSV or TSV, like Processing's `Table`.

The first line names the columns unless loaded with `header=False`.
Rows are handed out by reference, so reading a cell copies nothing:

```mojo
var scores = Table.load("scores.csv")
var best = scores.row(0).string("name")
for ref row in scores.rows():
    total += row.int("score")
```

Prints as CSV text, the header line first.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, var columns: List[String])
```

An empty table with these column names, to fill with `add_row`. The program stops if a name other than an empty one repeats.

### `load`

```mojo
@staticmethod
def load(
    path: String,
    *,
    header: Bool = True,
    separator: Optional[String] = None,
) raises -> Self
```

Load a CSV or TSV file.

The separator is a tab for a `.tsv` or `.tab` file and a comma
otherwise, unless `separator` names one. Quoted fields may hold
separators, newlines, and doubled quotes, as RFC 4180 has it. The
program stops if the separator is longer or shorter than one byte.

Raises if two columns have the same name, since a name could only
ever reach the first. Columns with an empty name may repeat, as
spreadsheets often save them, and are reached by index.

A relative `path` is resolved against the directory of the calling
source file, not the working directory, as `Image.load`'s is.

### `parse`

```mojo
@staticmethod
def parse(text: String, *, header: Bool = True, separator: String = ",") raises -> Self
```

Parse CSV or TSV text already in memory. Raises for a repeated column name, as `load` does. The program stops if `separator` is longer or shorter than one byte.

## Methods

### `row_count`

```mojo
def row_count(self) -> Int
```

The number of rows, the header line not counted.

### `column_count`

```mojo
def column_count(self) -> Int
```

The number of columns: the header's, or the widest row's.

### `columns`

```mojo
def columns(self) -> List[String]
```

The column names, or an empty list for a table with no header.

### `has_column`

```mojo
def has_column(self, name: String) -> Bool
```

Whether a column has this name.

### `row`

```mojo
def row(ref self, index: Int) raises -> ref[self._rows["element"]] TableRow
```

Row `index`, from 0 to `row_count() - 1`, by reference. An index outside that range raises.

### `rows`

```mojo
def rows(ref self) -> Span[TableRow, origin_of(self._rows["element"])]
```

Every row, in order, by reference: `for ref row in t.rows()`.

Rows can be edited through it but not added or removed; that is
`add_row` and `remove_row`.

### `add_row`

```mojo
def add_row(mut self) -> ref[self._rows["element"]] TableRow
```

Append an empty row and return it, to fill with `set`.

```mojo
ref row = scores.add_row()
row.set("name", "Ada")
row.set("score", 120)
```

```mojo
def add_row(mut self, *cells: TextValue) raises
```

Append a row of strings, numbers, and bools, one per column in order: `scores.add_row("Ada", 120)`.

A table with a header takes exactly one cell per column; one without
grows to fit a longer row.

```mojo
def add_row(mut self, var cells: List[String]) raises
```

Append a row from a list of texts, one per column in order.

A table with a header takes exactly one cell per column; one without
grows to fit a longer row.

### `add_column`

```mojo
def add_column(mut self, name: String) raises
```

Append a column, empty in every row. The cells of a row with more of them than the table has columns move right by one.

### `remove_column`

```mojo
def remove_column(mut self, name: String) raises
```

Remove the named column from the header and every row; the columns after it move left by one.

```mojo
def remove_column(mut self, index: Int) raises
```

Remove column `index`, from 0, as the named form.

### `remove_row`

```mojo
def remove_row(mut self, index: Int) raises
```

Remove row `index`; the rows after it move up by one.

### `find_row_index`

```mojo
def find_row_index(self, column: String, value: TextValue) raises -> Optional[Int]
```

The index of the first row whose cell in the named column holds `value`, or `None`; `row(index)` reaches it by reference.

A string is compared with the cell's text, exactly. A number or a
bool is compared with what the cell reads as, so 120 finds `120` and
`120.0`.

An index rather than the row, since there is no optional reference:
`ref row = t.row(t.find_row_index("name", "Ada").value())`.

```mojo
def find_row_index(self, column: Int, value: TextValue) raises -> Optional[Int]
```

The index of the first row whose cell in column `column`, from 0, holds `value`, or `None`, as the named form.

### `find_row_indices`

```mojo
def find_row_indices(self, column: String, value: TextValue) raises -> List[Int]
```

The indices of every row whose cell in the named column holds `value`, in order, compared as `find_row_index` does.

```mojo
def find_row_indices(self, column: Int, value: TextValue) raises -> List[Int]
```

The indices of every row whose cell in column `column`, from 0, holds `value`, in order, as the named form.

### `sort`

```mojo
def sort(mut self, column: String, *, descending: Bool = False) raises
```

Order the rows by the named column, smallest first.

By number when every cell in the column is one, so `"10"` follows
`"9"`; by text otherwise. Stable: rows that tie keep their order. A
`nan` cell counts as a number, and goes last either way.

```mojo
def sort(mut self, column: Int, *, descending: Bool = False) raises
```

Order the rows by column `column`, from 0, as the named form.

### `save`

```mojo
def save(self, path: String, *, separator: Optional[String] = None) raises
```

Write the table as CSV or TSV, the header line first.

The separator follows `load`'s rule, including its one-byte limit. A
field is quoted only when it holds the separator, a quote, or a line
break, so a file `load` read is written back as it was. A table left
with rows but no columns loads back with one column, named `""`,
since a file can't hold a row of no cells. A relative `path` is
resolved against the directory of the calling source file, as
`load`'s is.

### `format`

```mojo
def format(self, *, separator: String = ",") -> String
```

The table as CSV text, or TSV with `separator="	"`, as `save` writes it, without the line break at the end. `parse` reads it back.

The program stops if `separator` is longer or shorter than one byte.
