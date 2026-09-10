# The rows of the CSV on stdin as one JSON array of rows, each row an array
# of strings. RFC 4180: a comma separates cells, a quoted cell may hold
# commas, doubled quotes and line breaks, and a record ends at a line break
# outside quotes. Every cell is a string, since a CSV carries no types, and
# is spelled by json_encode_string from the structs runtime loaded ahead of
# this program.
#
#   a,"b, c",""""    ->  [["a","b, c","\""]]
#   x,"two
#   lines"           ->  [["x","two\nlines"]]

BEGIN {
  in_quotes = 0
  cell = ""
  row = ""
  row_cells = 0
  rows = 0
  printf "["
}

# Closes the cell being read and adds it to the row.
function end_cell() {
  if (row_cells > 0) {
    row = row ","
  }
  row = row json_encode_string(cell)
  row_cells++
  cell = ""
}

# Closes the row being read and prints it.
function end_row() {
  end_cell()
  if (rows > 0) {
    printf ","
  }
  printf "[%s]", row
  rows++
  row = ""
  row_cells = 0
}

# Reads character c inside a quoted cell, next_char being the one after it:
# a doubled quote is one quote, a lone quote closes the cell, anything else
# is the cell's. Returns how many characters it consumed, 1 or 2.
function read_quoted(c, next_char) {
  if (c != "\"") {
    cell = cell c
    return 1
  }
  if (next_char == "\"") {
    cell = cell "\""
    return 2
  }
  in_quotes = 0
  return 1
}

# Reads character c outside quotes: a quote opens a quoted cell, a comma
# ends the cell, anything else is the cell's.
function read_bare(c) {
  if (c == "\"") {
    in_quotes = 1
  } else if (c == ",") {
    end_cell()
  } else {
    cell = cell c
  }
}

{
  line = $0
  sub(/\r$/, "", line)
  n = length(line)
  i = 1
  while (i <= n) {
    if (in_quotes) {
      i += read_quoted(substr(line, i, 1), substr(line, i + 1, 1))
    } else {
      read_bare(substr(line, i, 1))
      i++
    }
  }
  if (in_quotes) {
    cell = cell "\n"
  } else {
    end_row()
  }
}

END {
  if (in_quotes) {
    print "csv: a quoted cell is still open at the end of the input" > "/dev/stderr"
    exit 1
  }
  printf "]\n"
}
