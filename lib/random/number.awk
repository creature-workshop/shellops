# Prints the whole number that the byte values on stdin make when they are
# read as one unsigned number, the first byte the highest. Reads the byte
# values separated by blanks or newlines. Exits 1 when there are none.
#
#   1 0              ->  256
#   255 255 255 255  ->  4294967295

function main(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    number = number * 256 + __values[__i]
    byte_count++
  }
}

END {
  if (byte_count == 0) {
    exit 1
  }
  printf "%.0f\n", number
}

{ main($0) }
