"""A row of cells written as a line of CSV or TSV."""


def _write_record(
    mut out: String, cells: List[String], width: Int, separator: String
):
    """Append one record, padded to `width` cells, and a line break.

    A lone empty field is quoted, or the line would read back as blank and
    be skipped. So is a record of no cells, written as one empty field.
    """
    var count = max(width, len(cells))
    if count <= 1 and (len(cells) == 0 or cells[0] == ""):
        out += '""\n'
        return
    for i in range(count):
        if i > 0:
            out += separator
        if i < len(cells):
            out += _quoted_if_needed(cells[i], separator)
    out += "\n"


def _quoted_if_needed(field: String, separator: String) -> String:
    if separator in field or '"' in field or "\n" in field or "\r" in field:
        return '"' + field.replace('"', '""') + '"'
    return field
