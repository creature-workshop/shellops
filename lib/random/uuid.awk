# Prints 16 byte values as a version 4 UUID (RFC 9562): the version and
# variant bits are set, and every other bit is as given. Reads the byte
# values on stdin, separated by blanks or newlines. Exits 1 when there are
# not exactly 16.
#
#   sixteen zeros  ->  00000000-0000-4000-8000-000000000000

function main(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    BYTE[byte_count++] = __values[__i] + 0
  }
}

# Prints the 16 bytes as hex in groups of 4, 2, 2, 2 and 6 bytes.
function print_uuid(__i) {
  BYTE[6] = BYTE[6] % 16 + 64
  BYTE[8] = BYTE[8] % 64 + 128
  for (__i = 0; __i < 16; __i++) {
    printf "%s%02x", (__i == 4 || __i == 6 || __i == 8 || __i == 10) ? "-" : "", BYTE[__i]
  }
  printf "\n"
}

END {
  if (byte_count != 16) {
    exit 1
  }
  print_uuid()
}

{ main($0) }
