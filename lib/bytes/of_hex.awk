# Prints the byte values that hex digits name, one to a line. Reads the
# digits on stdin, in either case, with no separators. Exits 1 at a line
# that is not an even number of hex digits.
#
#   616263  ->  97, 98 and 99, each on its own line

function main(line, __i) {
  if (length(line) % 2 == 1 || line ~ /[^0-9A-Fa-f]/) {
    exit 1
  }
  for (__i = 1; __i < length(line); __i += 2) {
    print digit(substr(line, __i, 1)) * 16 + digit(substr(line, __i + 1, 1))
  }
}

# The number from 0 to 15 that one hex digit names.
function digit(character) {
  return index("0123456789abcdef", tolower(character)) - 1
}

{ main($0) }
