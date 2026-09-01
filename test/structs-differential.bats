#!/usr/bin/env bats

# The differential suite: one table of structs programs, each run twice --
# once under STRUCTS_BACKEND=jq and once under STRUCTS_BACKEND=awk, in
# separate shells -- with the two answers compared. A drift fails the case
# named for the verb that drifted.
#
# This suite proves only that the backends agree. That jq itself answers
# per the structs contract is test/structs.api.bats; behavior only the awk
# backend has (the jq-verb refusal, the bare-machine install) is
# test/structs-awk-backend.bats. Agreement here plus a correct jq backend
# there makes the awk backend correct for every verb this table covers.
#
# Structured answers are compared semantically, not bytewise: both sides
# re-parse through one reference serializer (jq -cS), which washes out the
# two knowing formatting divergences -- the awk backend prints compact
# where jq pretty-prints, and object key order may differ. Raw text
# answers (@get of a string, @join, @unwrap) compare bytewise.

# The case programs are single-quoted on purpose: they expand inside the
# child shell each backend runs in, never here.
# shellcheck disable=SC2016

setup() {
  load helpers/setup.bash
  command -v jq >/dev/null 2>&1 \
    || skip "differential comparison needs jq for the reference backend"
}

: <<'DOC'
Runs one structs program in a fresh shell with the backend forced to $1.
The child sources .envrc itself, so backend selection happens in that shell
alone -- the suite's own loaded backend never leaks in. Before running the
program, the child verifies the forcing actually took: a broken override
would otherwise run every case on one backend and pass vacuously.

args:
  $1  The backend to force (jq | awk)
  $2  The program (a bash snippet speaking only structs verbs)
DOC
run_on_backend() {
  STRUCTS_BACKEND="$1" bash -c "
    . '$SHELLOPS_DIR/.envrc'
    if [ \"\$__structs__BACKEND\" != '$1' ]; then
      echo \"backend forcing broke: wanted $1, got \$__structs__BACKEND\" >&2
      exit 90
    fi
    $2
  "
}

: <<'DOC'
Re-parses one backend's answer through the reference serializer (jq -cS)
so the comparison sees the value rather than the formatting. An answer
that does not parse fails here instead of comparing as garbage.
DOC
reserialize() {
  printf '%s\n' "$1" | jq -cS .
}

: <<'DOC'
The differential assertion: runs one program under the jq backend and the
awk backend and fails unless both print the same non-empty answer. $1
picks the comparison -- "value" re-parses both answers through one backend
first (semantic equality for structured output), "raw" compares the
printed bytes (for verbs that answer in plain text).

args:
  $1  The comparison (value | raw)
  $2  The program
DOC
differential() {
  __differential__mode="$1"
  __differential__prog="$2"

  __differential__jq="$(run_on_backend jq "$__differential__prog")" \
    || fail "the jq backend refused the program"
  __differential__awk="$(run_on_backend awk "$__differential__prog")" \
    || fail "the awk backend refused the program"

  [ -n "$__differential__jq" ] \
    || fail "the jq backend answered nothing; there is no answer to compare"

  if [ "$__differential__mode" = value ]; then
    __differential__jq="$(reserialize "$__differential__jq")" \
      || fail "the jq backend's answer does not re-parse"
    __differential__awk="$(reserialize "$__differential__awk")" \
      || fail "the awk backend's answer does not re-parse"
  fi

  assert_equal "$__differential__awk" "$__differential__jq"
}

@test "obj: builds a document" {
  differential value '@obj ".name" jq ".version" 1.60'
}

# Lexeme keeping cannot be a differential case: jq 1.6 canonicalizes
# number lexemes on output (1.60 prints as 1.6) where later jq keeps
# them, so the reference answer depends on which jq is installed. The
# verbatim-lexeme contract is the awk backend's alone and is pinned in
# test/structs-awk-backend.bats; this number is one every jq prints
# back unchanged.
@test "obj/get: a canonical number survives build and read, bytewise" {
  differential raw 'o="$(@obj ".version" 1.5)"; @get "$o" ".version"'
}

@test "get: a string field answers as raw text" {
  differential raw '@get "{\"name\":\"jq\"}" ".name"'
}

@test "get: an absent path answers null" {
  differential raw '@get "{\"a\":1}" ".missing"'
}

@test "get: the default answers for an absent path" {
  differential raw '@get "{\"a\":1}" ".missing" fallback'
}

@test "get: fallback paths try in order" {
  differential value '@get "{\"edges\":[1,2]}" ".nodes" ".edges" "[]"'
}

@test "get: quoted keys reach names a bare segment cannot" {
  differential raw '@get "{\"a-b.c\":{\"x\":1}}" ".\"a-b.c\".x"'
}

@test "get: a nested object answers the same value" {
  differential value '@get "{\"a\":{\"b\":{\"c\":1}}}" ".a"'
}

@test "get: an array index" {
  differential raw '@get "[\"x\",\"y\"]" ".[1]"'
}

@test "get: the root path answers the whole document" {
  differential value '@get "{\"b\":1,\"a\":2}" "."'
}

@test "set: creates missing parents" {
  differential value '@set "{}" ".a.b" deep'
}

@test "set: a JSON value stays structured, a plain string stays a string" {
  differential value '@set "{}" ".n" "[1,2]" ".s" "not json"'
}

@test "set: overwrites an existing field" {
  differential value '@set "{\"a\":1,\"k\":\"old\"}" ".k" new'
}

@test "arr/push: accumulates in order" {
  differential value 'a="$(@arr one)"; @push "$a" "$(@wrap two)"'
}

@test "push: appends at a path" {
  differential value '@push "{\"tags\":[]}" ".tags" "$(@wrap fast)" "$(@wrap small)"'
}

@test "len: arrays by element, objects by key, strings by character, null 0" {
  differential raw '@len "[1,2,3]"; @len "{\"a\":1,\"b\":2}"; @len "\"abcd\""; @len null'
}

@test "keys: sorted for objects" {
  differential value '@keys "{\"b\":1,\"a\":2}"'
}

@test "keys: indices for arrays" {
  differential value '@keys "[\"x\",\"y\"]"'
}

@test "values: an object's values in key order" {
  differential value '@values "{\"a\":1,\"b\":\"x\"}"'
}

@test "first: the leading element" {
  differential value '@first "[\"a\",\"b\"]"'
}

@test "unwrap: a string decodes to raw text" {
  differential raw '@unwrap "\"text\""'
}

@test "unwrap/wrap: escapes survive a round trip" {
  differential raw '@unwrap "$(@wrap "$(printf "a\tb\nc")")"'
}

@test "strings: an escaped field serializes the same" {
  differential value '@obj ".k" "$(printf "a\tb\nc")"'
}

@test "strings: an escaped field reads back through get" {
  differential raw 's="$(@obj ".k" "$(printf "a\tb\nc")")"; @get "$s" ".k"'
}

@test "scalar: an array field coerces to its first element" {
  differential raw '@scalar "{\"v\":[\"one\",\"two\"]}" ".v"'
}

@test "scalar: a string field passes through" {
  differential raw '@scalar "{\"v\":\"solo\"}" ".v"'
}

@test "encode_string: quotes and escapes agree" {
  differential value '@encode_string "say \"hi\""'
}

@test "concat: joins two arrays" {
  differential value '@concat "[1]" "[2,3]"'
}

@test "intersect: the common elements" {
  differential value '@intersect "[\"a\",\"b\",\"c\"]" "[\"c\",\"a\"]"'
}

@test "split: on a delimiter" {
  differential value '@split "x y z" " "'
}

@test "split: defaults to newline" {
  differential value '@split "$(printf "l1\nl2")"'
}

@test "join: elements with a separator" {
  differential raw '@join "[\"x\",\"y\"]" ,'
}

@test "is_valid: judges text the same on both backends" {
  differential raw '@succeeds @is_valid "{\"a\":1}"; @succeeds @is_valid "not json"'
}

@test "reduce: the callback threads the accumulator" {
  differential value '__append() { @push "$1" "$2"; }; @reduce __append "[\"a\",\"b\"]" "[]"'
}

@test "map: transforms each element" {
  differential value '__len_of() { @len "$1"; }; @map __len_of "[\"ab\",\"c\"]"'
}

@test "foreach: visits each element in order" {
  differential raw '__say() { @unwrap "$1"; }; @foreach __say "[\"a\",\"b\"]"'
}

@test "find: a bash predicate picks the element" {
  differential value '__is_b() { [ "$(@unwrap "$1")" = b ]; }; @find __is_b "[\"a\",\"b\",\"c\"]"'
}

@test "composition: a build-and-read program answers the same" {
  differential raw '
    o="$(@obj ".name" jq ".ver" 1.6)"
    o="$(@set "$o" ".tags" "[]")"
    o="$(@push "$o" ".tags" "$(@wrap fast)")"
    printf "%s|%s|%s|%s\n" "$(@get "$o" ".name")" "$(@get "$o" ".ver")" "$(@len "$(@get "$o" ".tags")")" "$(@keys "$o")"
  '
}
