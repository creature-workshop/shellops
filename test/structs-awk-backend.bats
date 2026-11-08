#!/usr/bin/env bats

# Covers the awk backend on its own: that forcing it takes effect, that a
# jq-expression verb refuses loudly instead of guessing, the ported verbs'
# awk-side contract pins -- error and warning paths, number notation, jq's
# value ordering -- and the end-to-end claim the backend exists for:
# cli/install standing up a machine that has neither jq nor sudo.
# Verb-by-verb agreement with the jq backend lives in
# test/structs-differential.bats.

setup() {
  export STRUCTS_BACKEND=awk
  load helpers/setup.bash
  TMP="$(mktemp -d)"
}

teardown() {
  rm -rf "${TMP:-}"
}

@test "backend: awk is live when forced" {
  [ "$__structs__BACKEND" = awk ]
}

@test "@println: each element on its own line, as under jq" {
  run @println '["ready","two words",3]'
  assert_success
  assert_output "$(printf 'ready\ntwo words\n3')"
  run @println '[]'
  assert_success
  assert_output ''
}

@test "last/pop/shift: the array's ends, with the remainder" {
  [ "$(@last '["a","b","c"]')" = '"c"' ]
  [ "$(@last '[]')" = "null" ]
  [ "$(@pop '[1,2,3]')" = "$(printf '3\n[1,2]')" ]
  [ "$(@pop '[]')" = "$(printf 'null\n[]')" ]
  [ "$(@shift '[1,2,3]')" = "$(printf '1\n[2,3]')" ]
  [ "$(@shift '[]')" = "$(printf 'null\n[]')" ]
}

@test "last/first/pop/shift: a non-array is fatal, as it errors under jq" {
  run @last '{"a":1,"b":2}'
  assert_failure
  assert_output --partial "expected an array"
  run @first '{"a":1}'
  assert_failure
  run @pop '{"a":1}'
  assert_failure
  run @shift '"abc"'
  assert_failure
}

@test "take: a prefix, the whole array when short and a warning, a loud bad n" {
  [ "$(@take '[1,2,3]' 2)" = '[1,2]' ]
  [ "$(@take '[1,2,3]' 0)" = '[]' ]
  run --separate-stderr @take '[1,2]' 5
  assert_success
  assert_struct '[1,2]'
  assert [ "$stderr" = "WARN: @take: requested 5 elements but array only has 2" ]
  run @take '[1]' x
  assert_failure
}

@test "sum: numbers summed, null skipped, empty 0, non-numbers loud" {
  [ "$(@sum '[1,2,3]')" = 6 ]
  [ "$(@sum '[1,null,3]')" = 4 ]
  [ "$(@sum '[]')" = 0 ]
  run @sum '["a"]'
  assert_failure
}

# Pinned to what jq's add prints for the same arrays: totals must not lose
# precision to awk's default OFMT ("%.6g"), and the notation (plain vs
# exponent, shortest round-trip digits) must agree across backends.
@test "sum: full precision and jq's number notation survive the total" {
  [ "$(@sum '[10000000.5,1]')" = "10000001.5" ]
  [ "$(@sum '[0.1,0.2]')" = "0.30000000000000004" ]
  [ "$(@sum '[1.5,2.5]')" = "4" ]
  [ "$(@sum '[-0.5,-0.25]')" = "-0.75" ]
  [ "$(@sum '[10000000000000000,0]')" = "1e+16" ]
  [ "$(@sum '[0.00001,0]')" = "1e-05" ]
}

@test "unique: sorted per jq's value ordering, duplicates dropped" {
  [ "$(@unique '[3,1,2,1]')" = '[1,2,3]' ]
  [ "$(@unique '["b","a","b"]')" = '["a","b"]' ]
  [ "$(@unique '["a",true,null,2,false]')" = '[null,false,true,2,"a"]' ]
  [ "$(@unique '[{"b":1},{"a":2},{"a":2}]')" = '[{"a":2},{"b":1}]' ]
}

@test "difference/entries: subtraction and object entries agree with jq" {
  [ "$(@difference '["a","b","c"]' '["b"]')" = '["a","c"]' ]
  [ "$(@difference '["a"]' '[]')" = '["a"]' ]
  [ "$(@entries '{"b":1,"a":"x"}')" = '[{"key":"b","value":1},{"key":"a","value":"x"}]' ]
  [ "$(@entries '{}')" = '[]' ]
}

@test "typeof/compact: the type name at a path, one-line reserialization" {
  __pretty='{
  "a": 1
}'
  [ "$(@typeof '{"a":[1]}')" = "object" ]
  [ "$(@typeof '{"a":[1]}' '.a')" = "array" ]
  [ "$(@typeof '{"a":1}' '.missing')" = "null" ]
  [ "$(@compact "$__pretty")" = '{"a":1}' ]
}

@test "a jq-expression verb refuses loudly instead of guessing" {
  run -127 @filter '[1,2]' '. > 1'
  assert_output --partial "needs the jq backend"
}

# The two serialization contracts lib/structs/awk/serialize.awk documents:
# one compact line, number lexemes verbatim. jq canonicalizes lexemes
# differently across versions, so this pin lives here, where jq is not
# involved, rather than in the differential suite.
@test "obj/get: a number lexeme stays verbatim through compact build and read" {
  __doc="$(@obj '.name' jq '.version' 1.60)"
  assert_equal "$(json_of "$__doc")" '{"name":"jq","version":1.60}'
  run @get "$__doc" '.version'
  assert_success
  assert_output '1.60'
}

: <<'DOC'
Writes one executable stub named $2 into the bare machine at $1, with $3 as
its body.
DOC
stub() {
  printf '#!/bin/sh\n%s\n' "$3" > "$1/$2"
  chmod +x "$1/$2"
}

: <<'DOC'
Builds a PATH that offers what a fresh container does: a symlink clone of
the host's binaries minus jq and sudo, id claiming root, and the package
manager stubbed -- logging its argv into $1/calls, vouching for no installed
package, and carrying the pinned jq in its archive.
DOC
bare_machine() {
  mkdir -p "$1"

  for __dir in /usr/bin /bin; do
    for __f in "$__dir"/*; do
      __b="$(basename "$__f")"
      { [ "$__b" = jq ] || [ "$__b" = sudo ]; } && continue
      [ -e "$1/$__b" ] || ln -s "$__f" "$1/$__b" 2>/dev/null || true
    done
  done
  rm -f "$1/apt-get" "$1/apt" "$1/id" "$1/dpkg" "$1/apt-cache"

  stub "$1" apt-get "echo \"apt-get \$*\" >> \"$1/calls\""
  ln -s "$1/apt-get" "$1/apt"
  stub "$1" id 'echo 0'
  stub "$1" dpkg 'exit 1'
  stub "$1" apt-cache 'echo " jq | 1.6-2.1 | archive"'
}

@test "cli/install: runs on a machine with neither jq nor sudo" {
  bare_machine "$TMP/bare"
  PATH="$TMP/bare" command -v jq >/dev/null && skip "host jq outside /usr/bin and /bin"

  # env -u: the suite's STRUCTS_BACKEND export must not leak in, or the
  # child skips real backend detection and the test proves nothing.
  PROJ="$SHELLOPS_DIR" PATH="$TMP/bare" run env -u STRUCTS_BACKEND "$SHELLOPS_DIR/cli/install" --check jq
  assert_success
  assert_output --partial "jq"
  assert_output --partial "1.6"
}

@test "cli/install: installs the pinned jq from nothing, sudo-free as root" {
  bare_machine "$TMP/bare"
  PATH="$TMP/bare" command -v jq >/dev/null && skip "host jq outside /usr/bin and /bin"

  PROJ="$SHELLOPS_DIR" PATH="$TMP/bare" run env -u STRUCTS_BACKEND "$SHELLOPS_DIR/cli/install" jq
  assert_success
  run cat "$TMP/bare/calls"
  assert_output --partial "update"
  assert_output --partial "install -y jq=1.6"
}
