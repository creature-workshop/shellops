#!/usr/bin/env bats
# lib/regex: the regex type, a POSIX extended regular expression as a struct
# string, and the verbs that compose one from named parts.
#
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/regex/api.sh"
}

@test "@regex: an expression that compiles is one, as a struct string" {
  run @regex '[0-9]+'

  assert_success
  assert_output '"[0-9]+"'
}

@test "@regex: an expression that does not compile fails, naming the type" {
  run @regex '('

  assert_failure
  assert_output --partial "not of type regex"
}

@test "@regex: no argument fails, since a regex has no zero value" {
  run @regex

  assert_failure
}

@test "@is_regex: a wrapped expression that compiles is one; a bare expression and an unclosed group are not" {
  @wrap wrapped 'a|b'
  run @is_regex "$wrapped"
  assert_success

  run @is_regex 'a|b'
  assert_failure

  @wrap wrapped '('
  run @is_regex "$wrapped"
  assert_failure
}

@test "regex__is_valid: true for an expression grep -E compiles, false for one it does not" {
  run regex__is_valid 'OPS-[0-9]+'
  assert_success
  assert_output true

  run regex__is_valid '*a('
  assert_success
  assert_output false
}

@test "regex__literal: every metacharacter is escaped, so the text matches itself and nothing else" {
  run regex__literal 'a.b*(c)[d]{1}+?|^$'
  assert_success
  @wrap release 'a\.b\*\(c\)\[d\]\{1\}\+\?\|\^\$'
  assert_output "$release"

  run regex__literal 'x\y'
  assert_success
  @wrap wrapped 'x\\y'
  assert_output "$wrapped"

  literal="$(regex__literal 'a.b')"
  run regex__matches "$literal" 'a.b'
  assert_output true
  run regex__matches "$literal" 'axb'
  assert_output false
}

@test "regex__any: one of several parts, as a grouped alternation, and an error with no part" {
  @arr parts "$(regex__literal OPS)" "$(regex__literal BIZ)"
  run regex__any "$parts"
  assert_success
  assert_output '"(OPS|BIZ)"'

  @arr empty
  run regex__any "$empty"
  assert_failure
  assert_output --partial "at least one part"
}

@test "regex__seq: each part in turn, nothing between them" {
  @arr parts "$(regex__literal OPS-)" "$(@regex '[0-9]+')"
  run regex__seq "$parts"

  assert_success
  assert_output '"OPS-[0-9]+"'
}

@test "regex__optional, regex__many and regex__some: the part grouped, then the repetition" {
  part="$(regex__literal ab)"

  run regex__optional "$part"
  assert_output '"(ab)?"'
  run regex__many "$part"
  assert_output '"(ab)*"'
  run regex__some "$part"
  assert_output '"(ab)+"'

  run regex__matches "$(regex__some "$part")" 'xababx'
  assert_output true
  run regex__matches "$(regex__some "$part")" 'xabx'
  assert_output true
  run regex__matches "$(regex__some "$part")" 'xbax'
  assert_output false
}

@test "regex__anchored: the whole text and nothing less, the part grouped so an alternation is held as one" {
  anchored="$(regex__anchored "$(@regex 'a|b')")"
  run regex__ere "$anchored"
  assert_output '^(a|b)$'

  run regex__matches "$anchored" 'b'
  assert_output true
  run regex__matches "$anchored" 'xa'
  assert_output false
}

@test "regex__matches: true when the text matches anywhere, false when it does not, and a failure for an expression that does not compile" {
  @arr value "$(regex__literal OPS-)" "$(@regex '[0-9]+')"
  pattern="$(regex__seq "$value")"
  run regex__matches "$pattern" 'see OPS-12'
  assert_success
  assert_output true

  run regex__matches "$pattern" 'see OPS-'
  assert_success
  assert_output false

  @wrap wrapped '('
  run regex__matches "$wrapped" 'anything'
  assert_failure
  assert_output --partial "does not compile"
}

@test "regex__ere: the expression as grep -E, sed -E and awk read it, unwrapped" {
  run regex__ere "$(regex__literal 'a.b')"

  assert_success
  assert_output 'a\.b'
}

@test "@types: regex is loaded beside the scalars once the library is imported" {
  run printing @types

  assert_success
  assert_output --partial '"regex"'
}
