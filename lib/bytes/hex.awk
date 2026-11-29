# Prints byte values as lower-case hex digits, two for each byte, on one
# line. Reads the byte values on stdin: decimal numbers from 0 to 255,
# separated by blanks or newlines.
#
#   97 98 99  ->  616263

function main(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    printf "%02x", __values[__i] + 0
  }
}

END {
  printf "\n"
}

{ main($0) }
