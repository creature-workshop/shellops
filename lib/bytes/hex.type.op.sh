#!/bin/sh

:<<'DOC'
The hex type: binary data written as hex digits, a struct string of an even
number of the digits 0 to 9 and a to f. That is the text bytes__hex and
digest__sha256 print. A shell value in either case makes one, in lower
case. A value with an odd number of digits, or with any other character,
makes none. The zero value is the empty string, which is no bytes.
lib/structs/type.sh says what the methods mean.

  @hex 616263              ->  "616263"
  @hex 6A6B                ->  "6a6b"
  @hex                     ->  ""
  @hex 61626               ->  fails
  @is_hex "$(@wrap 6A6B)"  ->  fails
DOC
@type.hex() {
  @is() {
    string_is "$1" || return 1
    @unwrap __bytes__hex_is__text "$1"
    [ $(( ${#__bytes__hex_is__text} % 2 )) -eq 0 ] || return 1
    case "$__bytes__hex_is__text" in
      *[!0123456789abcdef]*) return 1 ;;
    esac
    return 0
  }

  @from() {
    case "$1" in
      *[ABCDEF]*) __hex_from__lower="$(println "$1" | tr ABCDEF abcdef)" ;;
      *) __hex_from__lower="$1" ;;
    esac
    @wrap __bytes__hex_from__out "$__hex_from__lower"
    @is "$__bytes__hex_from__out" || return 1
    println "$__bytes__hex_from__out"
  }

  @default() {
    printf '""\n'
  }
}
