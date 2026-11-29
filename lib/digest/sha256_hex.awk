# Prints the SHA-256 digest of a message as 64 lower-case hex digits. Reads
# the message on stdin as byte values: decimal numbers from 0 to 255,
# separated by blanks or newlines. Loaded after sha256.awk.
#
#   97 98 99  ->  ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad

function main(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    sha256_absorb(__values[__i] + 0)
  }
}

BEGIN {
  sha256_start()
}

END {
  sha256_finish()
  print sha256_hex()
}

{ main($0) }
