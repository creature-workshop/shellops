#!/bin/sh

. src/lexer/lex.sh
source \
  src/util/strings.sh \
  ./src/core/core.sh
import "$SHELLOPS_DIR/lib/structs/api.sh"
. "$ELSEWHERE/src/lexer/lex.sh"

: <<'DOC'
A parser that loads the lexer, the string helpers and the core. The load
below is prose, not a command.

  . src/lexer/lex.sh
DOC
parse() {
  lex "$1"
  printf '%s\n' "source src/lexer/lex.sh"
}
