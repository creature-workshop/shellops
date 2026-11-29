# Prints byte values as the octal escapes that printf writes as bytes, 64
# escapes to a line. Reads the byte values on stdin, separated by blanks or
# newlines. Exits 1 at a value that is not a whole number from 0 to 255.
#
#   0 255 10  ->  \000\377\012

function main(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    if (__values[__i] !~ /^[0-9]+$/ || __values[__i] + 0 > 255) {
      exit 1
    }
    print_escape(__values[__i] + 0)
  }
}

# Prints one escape, and ends the line after every 64th.
function print_escape(byte) {
  printf "\\%03o", byte
  if (++on_line == 64) {
    printf "\n"
    on_line = 0
  }
}

END {
  if (on_line) {
    printf "\n"
  }
}

{ main($0) }
