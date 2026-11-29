# Prints byte values as base64 (RFC 4648) on one line, with = padding.
# Reads the byte values on stdin: decimal numbers from 0 to 255, separated
# by blanks or newlines. Loaded after base64.awk.
#
#   117 115 101 114  ->  dXNlcg==

function main(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    take(__values[__i] + 0)
  }
}

# Keeps one byte, and prints four characters once three bytes are kept.
function take(byte) {
  KEPT[kept++] = byte
  if (kept == 3) {
    printf "%s%s%s", first_pair(), base64_character((KEPT[1] % 16) * 4 + int(KEPT[2] / 64)), base64_character(KEPT[2] % 64)
    kept = 0
  }
}

# The two characters that the first kept byte and the top of the second
# make. A second byte that is not kept counts as zero.
function first_pair(__second) {
  __second = kept > 1 ? KEPT[1] : 0
  return base64_character(int(KEPT[0] / 4)) base64_character((KEPT[0] % 4) * 16 + int(__second / 16))
}

# Prints the one or two bytes left over at the end, padded with =.
function print_remainder() {
  if (kept == 1) {
    printf "%s==", first_pair()
  }
  if (kept == 2) {
    printf "%s%s=", first_pair(), base64_character((KEPT[1] % 16) * 4)
  }
}

END {
  print_remainder()
  printf "\n"
}

{ main($0) }
