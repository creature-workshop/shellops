# The rows of a table as CSV lines, RFC 4180 with the least quoting: a cell
# is quoted only when it holds a comma, a quote or a line break, a quote
# inside is doubled, and every row is padded to the widest so a ragged
# table comes out rectangular.
#
#   [["a","b, c"],["x"]]  ->  a,"b, c"
#                             x,

# The cell as CSV text, quoted when it must be.
def cell:
  tostring
  | if test("[,\"\r\n]") then "\"" + gsub("\""; "\"\"") + "\"" else . end;

# The row padded with empty cells to $width.
def padded($width):
  . + [range(length; $width) | ""];

(map(length) | max // 0) as $width
| .[]
| padded($width)
| map(cell)
| join(",")
