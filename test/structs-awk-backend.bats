#!/usr/bin/env bats

# Covers the structs awk backend: the verbs ops install needs, run with
# STRUCTS_BACKEND=awk, against the values the jq backend produces -- plus the
# loud refusal of jq-expression verbs, and the end-to-end claim the backend
# exists for: cli/install standing up a machine that has neither jq nor sudo.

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

@test "obj/get: builds and reads back, with number lexemes kept" {
  __o="$(@obj '.name' jq '.version' 1.60)"
  [ "$__o" = '{"name":"jq","version":1.60}' ]
  [ "$(@get "$__o" '.name')" = "jq" ]
  [ "$(@get "$__o" '.version')" = "1.60" ]
}

@test "get: an absent path is null, and the default answers for it" {
  [ "$(@get '{"a":1}' '.missing')" = "null" ]
  [ "$(@get '{"a":1}' '.missing' fallback)" = "fallback" ]
}

@test "get: quoted keys reach names a bare segment cannot" {
  [ "$(@get '{"a-b.c":{"x":1}}' '."a-b.c".x')" = "1" ]
}

@test "set: creates missing parents the way jq assignment does" {
  [ "$(@set '{}' '.a.b' deep)" = '{"a":{"b":"deep"}}' ]
}

@test "set: a JSON value stays structured, a plain string stays a string" {
  [ "$(@set '{}' '.n' '[1,2]' '.s' 'not json')" = '{"n":[1,2],"s":"not json"}' ]
}

@test "arr/push: accumulates in order" {
  __a="$(@arr one)"
  __a="$(@push "$__a" "$(@wrap two)")"
  [ "$__a" = '["one","two"]' ]
}

@test "len: arrays by element, objects by key, strings by character, null 0" {
  [ "$(@len '[1,2,3]')" -eq 3 ]
  [ "$(@len '{"a":1,"b":2}')" -eq 2 ]
  [ "$(@len '"abcd"')" -eq 4 ]
  [ "$(@len 'null')" -eq 0 ]
}

@test "keys: sorted for objects, indices for arrays" {
  [ "$(@keys '{"b":1,"a":2}')" = '["a","b"]' ]
  [ "$(@keys '["x","y"]')" = '[0,1]' ]
}

@test "values/first/unwrap/scalar: the small readers agree with jq" {
  [ "$(@values '{"a":1,"b":"x"}')" = '[1,"x"]' ]
  [ "$(@first '["a","b"]')" = '"a"' ]
  [ "$(@unwrap '"text"')" = "text" ]
  [ "$(@scalar '{"v":["one","two"]}' '.v')" = "one" ]
}

@test "concat/intersect/split/join: the array combinators agree with jq" {
  [ "$(@concat '[1]' '[2,3]')" = '[1,2,3]' ]
  [ "$(@intersect '["a","b","c"]' '["c","a"]')" = '["a","c"]' ]
  [ "$(@split 'x y z' ' ')" = '["x","y","z"]' ]
  [ "$(@join '["x","y"]' ,)" = "x,y" ]
}

@test "is_valid/is_json: judge text, not trust it" {
  @is_valid '{"a":1}'
  run @is_valid 'not json'
  assert_failure
  [ "$(@encode_string 'say "hi"')" = '"say \"hi\""' ]
}

@test "strings: escapes survive a round trip" {
  __s="$(@obj '.k' "$(printf 'a\tb\nc')")"
  [ "$__s" = '{"k":"a\tb\nc"}' ]
  [ "$(@get "$__s" '.k')" = "$(printf 'a\tb\nc')" ]
}

@test "foreach/reduce: callbacks see each element" {
  __append() { @push "$1" "$2"; }
  [ "$(@reduce __append '["a","b"]' '[]')" = '["a","b"]' ]
}

@test "find: a bash predicate picks the element" {
  __is_b() { [ "$(@unwrap "$1")" = b ]; }
  [ "$(@find __is_b '["a","b","c"]')" = '"b"' ]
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
  assert_output '[1,2]'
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
  run @filter '[1,2]' '. > 1'
  assert_failure
  assert_output --partial "needs the jq backend"
}

# Byte parity cannot hold -- jq's @set pretty-prints where awk stays compact
# -- so the program's ANSWERS are compared, never its serialized documents.
@test "parity: a build-and-read program answers the same as jq" {
  # shellcheck disable=SC2016  # the program expands inside the child shell
  __prog='
    o="$(@obj ".name" jq ".ver" 1.6)"
    o="$(@set "$o" ".tags" "[]")"
    o="$(@push "$o" ".tags" "$(@wrap fast)")"
    printf "%s|%s|%s|%s\n" "$(@get "$o" ".name")" "$(@get "$o" ".ver")" "$(@len "$(@get "$o" ".tags")")" "$(@keys "$o")"
  '
  __awk_out="$(bash -c ". '$SHELLOPS_DIR/.envrc'; $__prog")"
  __jq_out="$(STRUCTS_BACKEND=jq bash -c ". '$SHELLOPS_DIR/.envrc'; $__prog")"
  [ -n "$__awk_out" ]
  [ "$__awk_out" = "$__jq_out" ]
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
