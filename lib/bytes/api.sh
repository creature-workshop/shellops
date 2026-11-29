#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Binary data as text. A shell variable cannot hold a NUL byte and awk reads
characters, so the functions of this module pass binary data to each other
as byte values: decimal numbers from 0 to 255, separated by blanks or
newlines.

The functions named bytes__of_* print the byte values of something. The
others read byte values on stdin and print them in another form, so the
two kinds join with a pipe:

  bytes__of_text 'user:token' | bytes__base64  ->  dXNlcjp0b2tlbg==

The hex and base64 types say whether a string is hex or base64 text before
a caller decodes it:

  @hex 6A6B                         ->  "6a6b"
  @is_base64 "$(@wrap dXNlcg==)"    ->  succeeds

Every function runs on od, printf and awk as POSIX defines them.
MODULE

@load_types "$SHELLOPS_DIR/lib/bytes"

# CONST: The directory of this module's awk programs.
__bytes__DIR="$SHELLOPS_DIR/lib/bytes"

: <<'PUB_FUN'
Prints the byte values of the text $1, with no newline added to it.

  bytes__of_text abc  ->  97 98 99
PUB_FUN
bytes__of_text() {
  printf '%s' "$1" | od -An -v -tu1
}

: <<'PUB_FUN'
Prints the byte values of the file at $1. Fails when the file cannot be
read.

  bytes__of_file ./dist/a.tar.gz  ->  31 139 8 0 ...
PUB_FUN
bytes__of_file() {
  od -An -v -tu1 "$1"
}

: <<'PUB_FUN'
Prints the byte values of everything on stdin.

  printf 'a\n' | bytes__of_stdin  ->  97 10
PUB_FUN
bytes__of_stdin() {
  od -An -v -tu1
}

: <<'PUB_FUN'
Prints the byte values that the hex digits $1 name, one to a line. The
digits may be in either case. Fails when $1 is not an even number of hex
digits.

  bytes__of_hex 616263  ->  97, 98 and 99, each on its own line
PUB_FUN
bytes__of_hex() {
  println "$1" | __bytes__awk of_hex
}

: <<'PUB_FUN'
Prints the byte values that the base64 text $1 encodes (RFC 4648), one to
a line. Blanks, newlines and the = padding in $1 are skipped. Fails at any
other character outside the base64 alphabet.

  bytes__of_base64 dXNlcg==  ->  117, 115, 101 and 114, each on its own line
PUB_FUN
bytes__of_base64() {
  println "$1" | __bytes__base64_awk of_base64
}

: <<'PUB_FUN'
Reads byte values on stdin and prints them as lower-case hex digits, two
for each byte, on one line.

  bytes__of_text abc | bytes__hex  ->  616263
PUB_FUN
bytes__hex() {
  __bytes__awk hex
}

: <<'PUB_FUN'
Reads byte values on stdin and prints them as base64 (RFC 4648) on one
line, with = padding.

  bytes__of_text user | bytes__base64  ->  dXNlcg==
PUB_FUN
bytes__base64() {
  __bytes__base64_awk base64_encode
}

: <<'PUB_FUN'
Reads byte values on stdin and writes the bytes themselves to stdout. Fails,
and writes nothing, when a value on stdin is not a whole number from 0 to
255.

  bytes__of_base64 "$encoded" | bytes__write > ./decoded.bin
PUB_FUN
bytes__write() {
  __bytes__write__escapes="$(__bytes__awk escapes)" || return 1

  println "$__bytes__write__escapes" | while IFS= read -r __bytes__write__line; do
    # shellcheck disable=SC2059  # the line is octal escapes alone, which printf writes as bytes
    printf "$__bytes__write__line"
  done
}

: <<'FUN'
Runs the awk program of this module named $1 over stdin. awk reads bytes
and not characters.

  __bytes__awk hex  ->  awk -f hex.awk
FUN
__bytes__awk() {
  LC_ALL=C awk -f "$__bytes__DIR/$1.awk"
}

: <<'FUN'
Runs the awk program of this module named $1 over stdin, with the base64
alphabet loaded ahead of it. awk reads bytes and not characters.

  __bytes__base64_awk base64_encode  ->  awk -f base64.awk -f base64_encode.awk
FUN
__bytes__base64_awk() {
  LC_ALL=C awk \
    -f "$__bytes__DIR/base64.awk" \
    -f "$__bytes__DIR/$1.awk"
}
