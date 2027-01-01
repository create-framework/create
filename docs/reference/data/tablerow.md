# TableRow

```mojo
struct TableRow
```

One row of a `Table`, its cells reached by column name or index.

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

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Methods

### `cells`

```mojo
def cells(self) -> List[String]
```

Every cell, as written, in the order of the columns; one the row is missing is empty. To copy a row into another table with the same columns: `other.add_row(row.cells())`.

### `string`

```mojo
def string(self, column: String, *, default: Optional[String] = None) raises -> String
```

The cell in the named column, as written.

With a `default`, a blank cell, or a column the table doesn't have,
reads as the default instead.

```mojo
def string(self, column: Int, *, default: Optional[String] = None) raises -> String
```

The cell in column `column`, from 0, as written, as the named form.

### `float`

```mojo
def float(self, column: String, *, default: OptionalNumber = None) raises -> Float64
```

The cell in the named column, parsed as a number.

With a `default`, a blank cell, or a column the table doesn't have,
reads as the default instead; any other text still raises.

```mojo
def float(self, column: Int, *, default: OptionalNumber = None) raises -> Float64
```

The cell in column `column`, from 0, parsed as a number, as the named form.

### `int`

```mojo
def int(self, column: String, *, default: Optional[Int] = None) raises -> Int
```

The cell in the named column, parsed as a whole number. One written as a float, such as `3.0` or `3e2`, is whole too, and one with a fraction, such as `1.5`, raises.

With a `default`, a blank cell, or a column the table doesn't have,
reads as the default instead; any other text still raises.

```mojo
def int(self, column: Int, *, default: Optional[Int] = None) raises -> Int
```

The cell in column `column`, from 0, parsed as a whole number, as the named form.

### `bool`

```mojo
def bool(self, column: String, *, default: Optional[Bool] = None) raises -> Bool
```

The cell in the named column as a truth value: `true` or `1`, `false` or `0`, case folded.

With a `default`, a blank cell, or a column the table doesn't have,
reads as the default instead; any other text still raises.

```mojo
def bool(self, column: Int, *, default: Optional[Bool] = None) raises -> Bool
```

The cell in column `column`, from 0, as a truth value, as the named form.

### `set`

```mojo
def set(mut self, column: String, value: TextValue) raises
```

Set the cell in the named column to a string, a number, or `True` or `False`, which is written `true` or `false`.

```mojo
def set(mut self, column: Int, value: TextValue) raises
```

Set the cell in column `column`, from 0, as the named form. Any cell that can be read by index can be set by it, including one past the table's columns in a row longer than the header.
