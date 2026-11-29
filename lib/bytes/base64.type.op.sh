#!/bin/sh

:<<'DOC'
The base64 type: binary data written as base64 text (RFC 4648), a struct
string of the letters, the digits, + and /, with = padding at the end so
that its length is a multiple of four. That is the text bytes__base64
prints. A shell value written that way makes one. A value of another
length, with a line break, or with padding anywhere but the end makes
none. The zero value is the empty string, which is no bytes.
lib/structs/type.sh says what the methods mean.

  @base64 dXNlcg==              ->  "dXNlcg=="
  @base64                       ->  ""
  @base64 dXNlcg                ->  fails
  @is_base64 "$(@wrap dXNl=g)"  ->  fails
DOC
@type.base64() {
  @is() {
    string_is "$1" || return 1
    @unwrap __bytes__base64_is__text "$1"
    [ $(( ${#__bytes__base64_is__text} % 4 )) -eq 0 ] || return 1
    __base64_is__body="${__bytes__base64_is__text%=}"
    __base64_is__body="${__base64_is__body%=}"
    case "$__base64_is__body" in
      *[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/]*) return 1 ;;
    esac
    return 0
  }

  @from() {
    @wrap __bytes__base64_from__out "$1"
    @is "$__bytes__base64_from__out" || return 1
    println "$__bytes__base64_from__out"
  }

  @default() {
    printf '""\n'
  }
}
