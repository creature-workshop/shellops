#!/bin/sh
# GENERATED FILE. DO NOT EDIT.
# Lowered from lib/structs/types/string.type.op.sh by kinds_lower. Any edit here is lost at the next
# ops compile, and CI refuses the tree while this file differs from what
# its source lowers to. Edit the source.

:<<'DOC'
The string type: a struct string, a shell value wrapped the way @wrap does,
so its struct spelling is quoted where its shell spelling is bare. Any
shell value makes one; only the wrapped spelling is one. The zero value is
the empty string. lib/structs/type.sh says what the roles mean.

  @string a b            ->  "a b"
  @is_string "$(@wrap x)" ->  succeeds
  @is_string x           ->  fails
  @string                ->  ""
DOC
string_is() {
  case "$1" in
    \") return 1 ;;
    \"*\") return 0 ;;
  esac
  return 1
}

string_from() {
  @wrap "$1"
}

string_default() {
  printf '""\n'
}
