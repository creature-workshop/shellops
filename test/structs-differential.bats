#!/usr/bin/env bats

# The differential suite: one table of rows, each a verb, a structs
# program, and the literal answer each backend must print. Each row runs
# three times, under STRUCTS_BACKEND=jq, awk and silt, in separate
# shells. Most rows declare one shared literal and assert each backend
# answers the literal and that the backends agree. The absolute legs
# validate each backend independently, so agreement can never rot into
# backends sharing the same wrong answer; the agreement leg names a drift
# as a drift.
#
# The SILT backend prints a map or a list as a SILT document, so a value
# row reads its answer back as JSON before comparing, and a raw row that
# prints a map or a list declares the document the SILT backend prints.
#
# A row may instead declare a literal per backend, pinning an answer
# where the backends intentionally diverge; the agreement leg is
# deliberately absent there, because the divergence is the row's point.
# Only version-stable divergence qualifies: behavior that shifts with the
# installed jq (number lexeme keeping -- jq 1.6 canonicalizes 1.60 to
# 1.6, jq 1.8 keeps it) cannot be table-pinned on the jq side at all and
# lives in the backend-specific suites.
#
# The registry case at the bottom pins the table to
# __structs__PORTED_VERBS: a verb ported to the awk and the SILT backend
# without a row in the table fails that case, so a new port cannot
# silently dodge differential coverage.
#
# That the jq backend answers per the structs contract is also
# test/structs.api.bats; behavior only the awk backend has (the jq-verb
# refusal, error and warning paths, number notation, the bare-machine
# install) is test/structs-awk-backend.bats, and behavior only the SILT
# backend has (the forms it reads, the verbs beyond the ported list, the
# jq-verb refusal) is test/structs-silt-backend.bats.
#
# Structured answers are compared semantically, not bytewise: both
# backends' answers and the expected literals re-parse through one
# reference serializer (jq -cS), which washes out the two knowing
# formatting divergences -- the awk backend prints compact where jq
# pretty-prints, and object key order may differ. Raw text answers (@get
# of a string, @join, @unwrap) compare bytewise, the literals included.

# The case programs are single-quoted on purpose: they expand inside the
# child shell each backend runs in, never here.
# shellcheck disable=SC2016

setup() {
  load helpers/setup.bash
  # shellcheck source=/dev/null  # SILT_DIR is where .envrc fetched strata
  . "$SILT_DIR/api.sh"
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
  $1  The backend to force (jq | awk | silt)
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
Re-parses one answer through the reference serializer (jq -cS) so the
comparison sees the value rather than the formatting. An answer that does
not parse fails here instead of comparing as garbage.
DOC
reserialize() {
  printf '%s\n' "$1" | jq -cS .
}

: <<'DOC'
Prints a SILT backend's answer as JSON: a document through strata's
translator, and a scalar, which the backend prints in its JSON spelling
already, as it is.
DOC
as_json() {
  case "$1" in
    [0-9]*.:* | [0-9]*.\"* | [0-9]*.[0-9]*:*)
      silt__to_json __as_json__text "$1"
      printf '%s\n' "$__as_json__text"
      ;;
    *) printf '%s\n' "$1" ;;
  esac
}

: <<'DOC'
The assertion for one table row: runs the program under the jq, the awk
and the SILT backend, then fails unless each backend's answer matches
its expected literal. When the row declares one shared literal, the
backends must also agree with each other -- that leg is implied by the
absolute ones and asserted anyway, so a stale literal and a backend
drift surface as distinct failures. Where the row declares a literal of
its own for a backend, that backend's agreement leg is deliberately
absent: the divergence is the row's point.

$2 picks the comparison -- "value" re-parses both answers and the
literals through the reference serializer (semantic equality for
structured output), "raw" compares the printed bytes (for verbs that
answer in plain text).

args:
  $1  The verb the row covers -- the table's verb column, read by the
      registry completeness case, so spell it as the registry does
  $2  The comparison (value | raw)
  $3  The program (a bash snippet speaking only structs verbs)
  $4  The answer the jq backend must print, literal
  $5  The answer the awk backend must print, literal; omit it when it
      answers $4
  $6  The answer the SILT backend must print, literal; omit it when it
      answers $4
DOC
differential() {
  __differential__mode="$2"
  __differential__prog="$3"
  __differential__want_jq="$4"
  __differential__want_awk="${5-$4}"
  __differential__want_silt="${6-$4}"

  { [ -n "$__differential__want_jq" ] && [ -n "$__differential__want_awk" ] && [ -n "$__differential__want_silt" ]; } \
    || fail "the row declares no expected answer; the case would prove nothing"

  __differential__jq="$(run_on_backend jq "$__differential__prog")" \
    || fail "the jq backend refused the program"
  __differential__awk="$(run_on_backend awk "$__differential__prog")" \
    || fail "the awk backend refused the program"
  __differential__silt="$(run_on_backend silt "$__differential__prog")" \
    || fail "the SILT backend refused the program"

  if [ "$__differential__mode" = value ]; then
    __differential__jq="$(reserialize "$__differential__jq")" \
      || fail "the jq backend's answer does not re-parse"
    __differential__awk="$(reserialize "$__differential__awk")" \
      || fail "the awk backend's answer does not re-parse"
    __differential__silt="$(reserialize "$(as_json "$__differential__silt")")" \
      || fail "the SILT backend's answer does not re-parse"
    __differential__want_jq="$(reserialize "$__differential__want_jq")" \
      || fail "the jq expectation does not re-parse"
    __differential__want_awk="$(reserialize "$__differential__want_awk")" \
      || fail "the awk expectation does not re-parse"
    __differential__want_silt="$(reserialize "$__differential__want_silt")" \
      || fail "the SILT expectation does not re-parse"
  fi

  assert_equal "$__differential__jq" "$__differential__want_jq"
  assert_equal "$__differential__awk" "$__differential__want_awk"
  assert_equal "$__differential__silt" "$__differential__want_silt"
  if [ "$__differential__want_jq" = "$__differential__want_awk" ]; then
    assert_equal "$__differential__awk" "$__differential__jq"
  fi
  if [ "$__differential__want_jq" = "$__differential__want_silt" ]; then
    assert_equal "$__differential__silt" "$__differential__jq"
  fi
}

# The table's numbers stay canonical (1.6, never 1.60): jq 1.6
# canonicalizes number lexemes on output where later jq keeps them, so a
# non-canonical lexeme would make a row's answer depend on which jq is
# installed. The verbatim-lexeme contract is the awk backend's alone and
# is pinned in test/structs-awk-backend.bats.
@test "obj: builds a document" {
  differential obj value '@obj ".name" jq ".version" 1.6' '{"name":"jq","version":1.6}'
}

@test "obj/get: a canonical number survives build and read, bytewise" {
  differential get raw 'o="$(@obj ".version" 1.5)"; @get "$o" ".version"' '1.5'
}

@test "get: a string field answers as raw text" {
  differential get raw '@get "{\"name\":\"jq\"}" ".name"' 'jq'
}

@test "get: an absent path answers null" {
  differential get raw '@get "{\"a\":1}" ".missing"' 'null'
}

@test "get: the default answers for an absent path" {
  differential get raw '@get "{\"a\":1}" ".missing" fallback' 'fallback'
}

@test "get: the default answers for an empty document" {
  differential get raw '@get "" ".missing" fallback' 'fallback'
}

@test "get: fallback paths try in order" {
  differential get value '@get "{\"edges\":[1,2]}" ".nodes" ".edges" "[]"' '[1,2]'
}

@test "get: a false at the preferred path is a value, not a miss" {
  differential get raw '@get "{\"a\":false,\"b\":1}" ".a" ".b" "d"' 'false'
}

@test "get: the default answers when every fallback path misses" {
  differential get raw '@get "{\"a\":null}" ".a" ".b" "fallback"' 'fallback'
}

@test "get: quoted keys reach names a bare segment cannot" {
  differential get raw '@get "{\"a-b.c\":{\"x\":1}}" ".\"a-b.c\".x"' '1'
}

@test "get: a nested object answers the same value" {
  differential get value '@get "{\"a\":{\"b\":{\"c\":1}}}" ".a"' '{"b":{"c":1}}'
}

# The divergent row: one value, three prints. The jq backend pretty-prints
# a structured answer, the awk backend prints it compact, and the SILT
# backend prints the document -- the formatting divergence the value rows
# wash out through the reference serializer, pinned here per backend by
# comparing the raw bytes.
@test "get: a structured answer pretty-prints on jq, compact on awk, and is a document on SILT" {
  differential get raw \
    '@get "{\"a\":{\"b\":1}}" ".a"' \
    "$(printf '{\n  "b": 1\n}')" \
    '{"b":1}' \
    '0."b":int=1'
}

@test "get: an array index" {
  differential get raw '@get "[\"x\",\"y\"]" ".[1]"' 'y'
}

@test "get: the root path answers the whole document" {
  differential get value '@get "{\"b\":1,\"a\":2}" "."' '{"a":2,"b":1}'
}

@test "get: an empty string at the preferred path falls through" {
  differential get raw '@get "{\"a\":\"\",\"b\":\"x\"}" ".a" ".b" "d"' 'x'
}

@test "get: the text null at the preferred path falls through" {
  differential get raw '@get "{\"a\":\"null\",\"b\":\"x\"}" ".a" ".b" "d"' 'x'
}

@test "set: creates missing parents" {
  differential set value '@set "{}" ".a.b" deep' '{"a":{"b":"deep"}}'
}

@test "set: a JSON value stays structured, a plain string stays a string" {
  differential set value \
    '@set "{}" ".n" "[1,2]" ".s" "not json"' \
    '{"n":[1,2],"s":"not json"}'
}

@test "set: overwrites an existing field" {
  differential set value '@set "{\"a\":1,\"k\":\"old\"}" ".k" new' '{"a":1,"k":"new"}'
}

@test "set: a null parent becomes a map" {
  differential set value '@set "{\"foo\":null}" ".foo.bar" baz' '{"foo":{"bar":"baz"}}'
}

@test "set: a null parent becomes a map as deep as the path goes" {
  differential set value '@set "{\"foo\":null}" ".foo.bar.baz" 1' '{"foo":{"bar":{"baz":1}}}'
}

@test "arr/push: accumulates in order" {
  differential push value 'a="$(@arr one)"; @push "$a" "$(@wrap two)"' '["one","two"]'
}

@test "push: appends at a path" {
  differential push value \
    '@push "{\"tags\":[]}" ".tags" "$(@wrap fast)" "$(@wrap small)"' \
    '{"tags":["fast","small"]}'
}

@test "len: arrays by element, objects by key, strings by character, null 0" {
  differential len raw \
    '@len "[1,2,3]"; @len "{\"a\":1,\"b\":2}"; @len "\"abcd\""; @len null' \
    "$(printf '3\n2\n4\n0')"
}

@test "keys: sorted for objects" {
  differential keys value '@keys "{\"b\":1,\"a\":2}"' '["a","b"]'
}

@test "keys: indices for arrays" {
  differential keys value '@keys "[\"x\",\"y\"]"' '[0,1]'
}

@test "values: an object's values in key order" {
  differential values value '@values "{\"a\":1,\"b\":\"x\"}"' '[1,"x"]'
}

@test "first: the leading element" {
  differential first value '@first "[\"a\",\"b\"]"' '"a"'
}

@test "last: the trailing element" {
  differential last value '@last "[\"a\",\"b\",\"c\"]"' '"c"'
}

@test "pop: the last element, then the remainder" {
  differential pop raw '@pop "[1,2,3]"' \
    "$(printf '3\n[1,2]')" \
    "$(printf '3\n[1,2]')" \
    "$(printf '3\n0.0:int=1\n0.1:int=2')"
}

@test "shift: the first element, then the remainder" {
  differential shift raw '@shift "[1,2,3]"' \
    "$(printf '1\n[2,3]')" \
    "$(printf '1\n[2,3]')" \
    "$(printf '1\n0.0:int=2\n0.1:int=3')"
}

@test "take: a prefix of the array" {
  differential take value '@take "[1,2,3]" 2' '[1,2]'
}

@test "sum: numbers total" {
  differential sum raw '@sum "[1,2,3]"' '6'
}

@test "sum: an integral total of fractions prints without a fraction" {
  differential sum raw '@sum "[1.5,2.5]"' '4'
}

@test "sum: a null among the numbers counts for nothing" {
  differential sum raw '@sum "[1,null,3]"' '4'
}

# The SILT backend keeps the elements in the order they are first met,
# where jq sorts them.
@test "unique: duplicates dropped and the rest sorted, on every backend" {
  differential unique value '@unique "[3,1,2,1]"' '[1,2,3]'
}

@test "unique: strings sort by code point, and a shorter prefix comes first" {
  differential unique value '@unique "[\"cursor-cli\",\"cursor\",\"claude-cli\",\"cursor\"]"' '["claude-cli","cursor","cursor-cli"]'
}

@test "unique: maps sort by their keys, then by their values in key order" {
  differential unique value '@unique "[{\"b\":1,\"a\":2},{\"a\":1},{\"a\":2,\"b\":1}]"' '[{"a":1},{"b":1,"a":2}]'
}

@test "difference: the first array minus the second" {
  differential difference value \
    '@difference "[\"a\",\"b\",\"c\"]" "[\"b\"]"' \
    '["a","c"]'
}

@test "entries: key/value pairs in insertion order" {
  differential entries value \
    '@entries "{\"b\":1,\"a\":\"x\"}"' \
    '[{"key":"b","value":1},{"key":"a","value":"x"}]'
}

@test "typeof: the type name at a path" {
  differential typeof raw '@typeof "{\"a\":[1]}" ".a"' 'array'
}

@test "compact: a pretty document reserializes to one line, and to its document on SILT" {
  differential compact raw '@compact "$(printf "{\n  \"a\": 1\n}")"' \
    '{"a":1}' \
    '{"a":1}' \
    '0."a":int=1'
}

@test "compact: an empty list prints as [] on every backend" {
  differential compact raw '@compact "[]"' '[]'
}

@test "compact: an empty map prints as {} on every backend" {
  differential compact raw '@compact "{}"' '{}'
}

@test "let: binds text, a structured value and the empty string the same on every backend" {
  differential let raw \
    '@let "{\"a\":\"x y\",\"b\":{\"c\":[1,2]},\"n\":7}" __t__ a b n z; printf "%s|%s|%s|%s" "$__t__a" "$__t__b" "$__t__n" "$__t__z"' \
    'x y|{"c":[1,2]}|7|' \
    'x y|{"c":[1,2]}|7|' \
    "$(printf 'x y|0."c":list\n1.0:int=1\n1.1:int=2|7|')"
}

@test "let: a dotted key binds the same on every backend" {
  differential let raw \
    '@let "{\"s\":{\"t\":\"deep\"},\"o\":{\"n\":{\"x\":1}}}" __t__ s.t o.n s.missing; printf "%s|%s|%s" "$__t__s_t" "$__t__o_n" "$__t__s_missing"' \
    'deep|{"x":1}|' \
    'deep|{"x":1}|' \
    'deep|0."x":int=1|'
}

@test "let: a quote in a value binds as written on every backend" {
  differential let raw \
    '@let "$(@obj ".v" "it'"'"'s")" __t__ v; printf "%s" "$__t__v"' \
    "it's"
}

@test "unwrap: a string decodes to raw text" {
  differential unwrap raw '@unwrap "\"text\""' 'text'
}

@test "unwrap/wrap: escapes survive a round trip" {
  differential unwrap raw \
    '@unwrap "$(@wrap "$(printf "a\tb\nc")")"' \
    "$(printf 'a\tb\nc')"
}

@test "strings: an escaped field serializes the same" {
  differential obj value '@obj ".k" "$(printf "a\tb\nc")"' '{"k":"a\tb\nc"}'
}

@test "strings: an escaped field reads back through get" {
  differential get raw \
    's="$(@obj ".k" "$(printf "a\tb\nc")")"; @get "$s" ".k"' \
    "$(printf 'a\tb\nc')"
}

@test "scalar: an array field coerces to its first element" {
  differential scalar raw '@scalar "{\"v\":[\"one\",\"two\"]}" ".v"' 'one'
}

@test "scalar: a string field passes through" {
  differential scalar raw '@scalar "{\"v\":\"solo\"}" ".v"' 'solo'
}

@test "encode_string: quotes and escapes agree" {
  differential encode_string value '@encode_string "say \"hi\""' '"say \"hi\""'
}

@test "concat: joins two arrays" {
  differential concat value '@concat "[1]" "[2,3]"' '[1,2,3]'
}

@test "intersect: the common elements" {
  differential intersect value \
    '@intersect "[\"a\",\"b\",\"c\"]" "[\"c\",\"a\"]"' \
    '["a","c"]'
}

@test "split: on a delimiter" {
  differential split value '@split "x y z" " "' '["x","y","z"]'
}

@test "split: defaults to newline" {
  differential split value '@split "$(printf "l1\nl2")"' '["l1","l2"]'
}

@test "join: elements with a separator" {
  differential join raw '@join "[\"x\",\"y\"]" ,' 'x,y'
}

@test "is_valid: judges text the same on both backends" {
  differential is_valid raw \
    '@succeeds @is_valid "{\"a\":1}"; @succeeds @is_valid "not json"' \
    "$(printf 'true\nfalse')"
}

@test "reduce: the callback threads the accumulator" {
  differential reduce value \
    '__append() { @push "$1" "$2"; }; @reduce __append "[\"a\",\"b\"]" "[]"' \
    '["a","b"]'
}

@test "map: transforms each element" {
  differential map value \
    '__len_of() { @len "$1"; }; @map __len_of "[\"ab\",\"c\"]"' \
    '[2,1]'
}

@test "map: a callback's bare string joins as a string" {
  differential map value \
    '__tag() { printf "%s here\n" "$(@unwrap "$1")"; }; @map __tag "[\"ab\",\"c\"]"' \
    '["ab here","c here"]'
}

@test "map: an empty array maps to the empty array" {
  differential map value \
    '__len_of() { @len "$1"; }; @map __len_of "[]"' \
    '[]'
}

@test "foreach: visits each element in order" {
  differential foreach raw \
    '__say() { @unwrap "$1"; }; @foreach __say "[\"a\",\"b\"]"' \
    "$(printf 'a\nb')"
}

@test "find: a bash predicate picks the element" {
  differential find value \
    '__is_b() { [ "$(@unwrap "$1")" = b ]; }; @find __is_b "[\"a\",\"b\",\"c\"]"' \
    '"b"'
}

@test "composition: a build-and-read program answers the same" {
  differential composition raw '
    o="$(@obj ".name" jq ".ver" 1.6)"
    o="$(@set "$o" ".tags" "[]")"
    o="$(@push "$o" ".tags" "$(@wrap fast)")"
    printf "%s|%s|%s|%s\n" "$(@get "$o" ".name")" "$(@get "$o" ".ver")" "$(@len "$(@get "$o" ".tags")")" "$(@keys "$o")"
  ' \
    'jq|1.6|1|["name","tags","ver"]' \
    'jq|1.6|1|["name","tags","ver"]' \
    "$(printf 'jq|1.6|1|0.0:str="name"\n0.1:str="tags"\n0.2:str="ver"')"
}

: <<'DOC'
The awk backend's ported-verb registry, read fresh from the file that
declares it, so the completeness case tracks the declaration itself rather
than a copy that could go stale. One verb per line.
DOC
ported_verbs() {
  (
    . "$SHELLOPS_DIR/lib/structs/awk/backend.sh"
    for __ported_verbs__verb in $__structs__PORTED_VERBS; do
      printf '%s\n' "$__ported_verbs__verb"
    done
  )
}

: <<'DOC'
The table's verb column: the verb named by each differential row in this
file, deduplicated. Reading it depends on every row keeping its verb and
comparison on the `differential` line itself; wrapped rows put only the
program and the expected literals on continuation lines.
DOC
table_verbs() {
  awk '$1 == "differential" && ($3 == "value" || $3 == "raw") { print $2 }' \
    "$BATS_TEST_FILENAME" \
    | sort -u
}

@test "registry: every ported verb has a row in the table" {
  __registry="$(ported_verbs)"
  [ -n "$__registry" ] \
    || fail "read no verbs from the awk backend's registry"

  __covered="$(table_verbs)"
  __missing=""
  for __verb in $__registry; do
    if ! printf '%s\n' "$__covered" | grep -qx "$__verb"; then
      __missing="$__missing $__verb"
    fi
  done
  [ -z "$__missing" ] \
    || fail "ported verbs with no differential row:$__missing"
}
