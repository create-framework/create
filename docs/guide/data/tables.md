# Tables

A table is data in rows and columns, like a spreadsheet: a high-score list, a level's enemy spawns,
the stats of every item in a shop. Tables are usually kept in CSV files (comma-separated values) or
TSV files (tab-separated values), plain text files that every spreadsheet program can open and save.
This page explains how to read, change, and save them, and how to find, count, and remove rows.
Structured data with nesting, such as a settings file, is better kept as [JSON](json.md).

## Reading a table

A `Table` holds the rows of a CSV or TSV file, each made of cells of text, like Processing's
`Table`. A high-score list, read from a string and sorted from the highest score down:

```mojo
from create import *


struct Scores(Program):
    var table: Table

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var table = Table.parse("name,score\nAda,120\nGrace,95\nAlan,140")
        table.sort("score", descending=True)
        self.table = table^

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        var y = 100.0
        for ref row in self.table.rows():
            canvas.text(row.string("name") + ": " + String(row.int("score")), (0, y))
            y -= 40


def main() raises:
    run[Scores]("Scores")
```

## Loading, changing, and saving a file

A file is loaded, changed, and saved again like this:

```mojo
# In `__init__`, with scores.csv's header line "name,score":
var table = Table.load("scores.csv")
for ref row in table.rows():
    print(row.string("name"), row.int("score"))

table.add_row("Ada", 120)
table.sort("score", descending=True)
table.save("scores.csv")
```

- **Loading:** `Table.load(path)` reads a file, `Table.parse(text)` reads a string, and
  `Table(columns)` builds an empty table with the given column names. The first line of a file names
  the columns, unless you pass `header=False`. Two columns can't share a name, so a file that
  repeats one raises an error, though any number may have no name at all. Cells are separated by
  tabs in a `.tsv` or `.tab` file and by commas otherwise, unless `separator=` names another
  separator. The program stops if the separator is longer or shorter than one byte.
- **Changing rows:** `table.row(i)` and `for ref row in table.rows()` give the rows themselves, not
  copies, so setting a cell through them changes the table: `row.set("score", 150)`. `set` takes a
  string, a number, or `True` or `False`.
- **Adding a row:** `table.add_row("Ada", 120)` adds a row at the end, with one value for each
  column, in order. `ref row = table.add_row()` adds an empty row instead and gives it back, to fill
  in by column name.
- **Cells are text until you read them** as something else: `row.string`, `row.float`, `row.int`,
  and `row.bool` read a cell, by its column's name or its position, and convert the text each time.
  `row.int` reads a whole number however it is written, so `120`, `120.0`, and `1.2e2` are all 120.
  Reading a cell as a type it can't be, such as `"Ada"` as a number, raises an error naming the
  column, the cell, and the file and line the row was loaded from.
- **`sort(column, descending=)`** sorts the rows by one column, and keeps rows with equal values in
  the order they were in. It sorts by number only when every cell in the column is a number, so a
  single blank cell makes it sort the whole column alphabetically, as text. A `nan` cell counts as a
  number, and its row goes last whichever way the column is sorted.
- **`save`** writes the table back to a file. It puts a cell in quotes only when it has to, such as
  when the cell contains a comma. The save happens whole or not at all, so a crash during it leaves
  the old file as it was (see [Saves happen whole](files.md#saves-happen-whole)).
- **As text:** `print(table)` shows the whole table as CSV, and `print(row)` one row.
  `table.format(separator="\t")` gives the table as a string, separated by commas unless
  `separator=` names another separator, such as to copy it to the clipboard for a spreadsheet.

## Missing values

A spreadsheet is often filled in only partly, and a file written by an older version of the program
may lack a column. Give a default, and a blank cell or a missing column reads as the default:

```mojo
# In `__init__`, with enemies.csv's header line "name,hp":
for ref row in Table.load("enemies.csv").rows():
    var hp = row.int("hp", default=10)  # 10 for a blank cell
    var speed = row.float("speed", default=1.5)  # 1.5, as there is no such column
```

`string`, `float`, `int`, and `bool` all take a `default`. A cell that holds something else, such as
`many` for a number, raises an error all the same, since it is more likely a mistake in the file
than a value left out. Without a default, a blank cell reads as an empty string, and raises an error
when read as a number, or as true or false.

## Finding, removing, and counting rows

Most tables need more than reading every row in turn. A high-score list has to find a player's row
to update it, and keep only the best scores; a shop has to find the item the player picked.

**Counting.** `table.row_count()` is how many rows the table has, not counting the line of column
names, and `table.column_count()` how many columns. Rows are numbered from 0, so the last row is
`table.row(table.row_count() - 1)`.

**Finding a row.** `table.find_row_index(column, value)` looks down a column for the first cell that
holds `value`, and gives that row's position. It gives an `Optional[Int]`: a position when it finds
one, and `None` when no row matches, so check it before using it (see [Optional
values](../basics/mojo.md#optional-values)). `table.row(index)` then gives the row itself, to read
or change:

```mojo
# In `update`: record a new score for a player, adding them if they are new.
var index = self.table.find_row_index("name", self.name)
if index:
    ref row = self.table.row(index.value())
    row.set("score", max(row.int("score"), self.score))  # keep their best
else:
    self.table.add_row(self.name, self.score)
```

A string is compared with the cell's text, and has to match it exactly. A number is compared with
the number in the cell, so `table.find_row_index("score", 120)` finds a cell that holds `120` or
`120.0`, and `True` finds one that holds `true` or `1`. `table.find_row_indices(column, value)`
gives a list of the positions of every row that matches, in order. The list is empty when no row
matches.

**Removing a row.** `table.remove_row(index)` removes the row at `index`, and the rows after it move
up to fill the gap. So to keep only the ten best scores, sort the table and then remove the last row
until ten are left:

```mojo
# In `update`, once a score is recorded:
self.table.sort("score", descending=True)
while self.table.row_count() > 10:
    self.table.remove_row(self.table.row_count() - 1)
```

**Adding a whole row at once.** `table.add_row("Linus", 80)` takes the row's values one after
another, and `table.add_row(cells)` takes them as a list of texts, such as the parts of a line of
text the program has split. `row.cells()` gives such a list, every cell of a row in order, so
`best.add_row(row.cells())` copies a row to another table with the same columns. Either way, a table
with column names must be given exactly one value for each of its columns, and raises an error
otherwise.

**Columns.** `table.columns()` is the list of column names, and `table.has_column(name)` is whether
there is a column of that name. `table.add_column(name)` adds a column at the end, empty in every
row, and `table.remove_column(name)` removes one from every row, moving the columns after it left by
one.
