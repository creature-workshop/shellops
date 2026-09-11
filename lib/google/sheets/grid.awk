# The cells of an A1 range, read from stdin as the text after the tab's
# name, as the indexes Google's GridRange counts: rows and columns from 0,
# ends exclusive, and a side left out where the range is open that way.
#
#   A2:B200  ->  {"startRowIndex":1,"endRowIndex":200,"startColumnIndex":0,"endColumnIndex":2}
#   A:B      ->  {"startColumnIndex":0,"endColumnIndex":2}
#   2:3      ->  {"startRowIndex":1,"endRowIndex":3}
#   B2       ->  {"startRowIndex":1,"endRowIndex":2,"startColumnIndex":1,"endColumnIndex":2}
#   A2:A     ->  {"startRowIndex":1,"startColumnIndex":0,"endColumnIndex":1}

# The index Google counts column LETTERS by, A being 0.
function column_index(letters, __index, __i) {
  __index = 0
  for (__i = 1; __i <= length(letters); __i++) {
    __index = __index * 26 + index("ABCDEFGHIJKLMNOPQRSTUVWXYZ", substr(letters, __i, 1))
  }
  return __index - 1
}

# Splits corner TEXT, letters then digits, into the letters and the row
# number, either of which may be absent.
function read_corner(text, __letters, __row) {
  corner_letters = text
  corner_row = ""
  if (match(text, /[0-9]+$/)) {
    corner_letters = substr(text, 1, RSTART - 1)
    corner_row = substr(text, RSTART)
  }
}

# Adds one "key":value pair to the object being printed.
function emit(key, value) {
  printf "%s\"%s\":%d", (emitted ? "," : ""), key, value
  emitted = 1
}

{
  cells = toupper($0)
  gsub(/[[:space:]]/, "", cells)
  n = split(cells, corners, ":")
  read_corner(corners[1])
  from_letters = corner_letters
  from_row = corner_row
  if (n > 1) {
    read_corner(corners[2])
  }
  to_letters = corner_letters
  to_row = corner_row

  printf "{"
  if (from_row != "") {
    emit("startRowIndex", from_row - 1)
  }
  if (to_row != "") {
    emit("endRowIndex", to_row)
  }
  if (from_letters != "") {
    emit("startColumnIndex", column_index(from_letters))
  }
  if (to_letters != "") {
    emit("endColumnIndex", column_index(to_letters) + 1)
  }
  printf "}\n"
}
