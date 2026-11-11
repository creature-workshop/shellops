#!/usr/bin/env bash

: <<'DOC'
Comparing a struct with the JSON it spells, whichever backend printed it.
DOC

: <<'DOC'
Print the compact JSON spelling of the struct "$1". Fails, printing nothing,
for text that is not a struct.

A struct's text belongs to the live backend: JSON under jq and awk, a SILT
document under silt. A test that compares a struct to a JSON literal reads
the struct through this function, so the comparison holds on every backend.

  json_of "$(@arr a b)"  ->  ["a","b"]
DOC
json_of() {
  @to_json __json_of__out "$1" 2>/dev/null || return 1
  println "$__json_of__out"
}

: <<'DOC'
Print the compact JSON spelling of the value at the path "$2" of the struct
"$1", and null where the path holds nothing. The path is one a structs verb
reads: keys and list indexes, with no jq expression.

  json_at '{"tests":{"unit":["a.bats"]}}' .tests  ->  {"unit":["a.bats"]}
  json_at '{"name":"lib"}' .name                  ->  "lib"
DOC
json_at() {
  @member __json_at__value "$1" "$2" || return 1
  @to_json __json_at__out "$__json_at__value" || return 1
  println "$__json_at__out"
}

: <<'DOC'
Print the value at the path "$2" of the struct "$1" as text: a string
without its quotes, a number or a boolean as written, null where the path
holds nothing, and a list or an object as compact JSON.

  text_at '{"name":"lib","n":2}' .name  ->  lib
  text_at '{"name":"lib","n":2}' .n     ->  2
DOC
text_at() {
  @member __text_at__value "$1" "$2" || return 1
  @typeof __text_at__type "$__text_at__value"
  case "$__text_at__type" in
    array | object) @to_json __text_at__out "$__text_at__value" ;;
    *) @get __text_at__out "$1" "$2" ;;
  esac
  println "$__text_at__out"
}

: <<'DOC'
Print how many elements the list, or members the object, at the path "$2"
of the struct "$1" has. The path defaults to the struct itself.

  count_at '[1,2,3]'           ->  3
  count_at '{"a":[1,2]}' .a    ->  2
DOC
count_at() {
  @member __count_at__value "$1" "${2:-.}" || return 1
  @len __count_at__out "$__count_at__value" || return 1
  println "$__count_at__out"
}

: <<'DOC'
Print the compact JSON spelling of the struct "$1" with the members of
every object in the order of their keys, so two structs that hold the same
members print the same text.

  sorted_json_of '{"b":1,"a":{"d":2,"c":3}}'  ->  {"a":{"c":3,"d":2},"b":1}
DOC
sorted_json_of() {
  @to_json __sorted_json_of__json "$1" 2>/dev/null || return 1
  silt__from_json --sort __sorted_json_of__doc <<< "$__sorted_json_of__json" || return 1
  silt__to_json __sorted_json_of__out "$__sorted_json_of__doc" || return 1
  println "$__sorted_json_of__out"
}

: <<'DOC'
Print the value at the path "$2" of the struct "$1" as sorted_json_of
prints a struct.

  sorted_json_at '{"cov":{"mode":"line","min":90}}' .cov  ->  {"min":90,"mode":"line"}
DOC
sorted_json_at() {
  @member __sorted_json_at__value "$1" "$2" || return 1
  sorted_json_of "$__sorted_json_at__value"
}

: <<'DOC'
Print the elements of the list at the path "$2" of the struct "$1" as
text, with the separator "$3" between them.

  joined_at '{"paths":["lib","cli"]}' .paths ,  ->  lib,cli
DOC
joined_at() {
  @member __joined_at__list "$1" "$2" || return 1
  @join __joined_at__out "$__joined_at__list" "$3" || return 1
  println "$__joined_at__out"
}

: <<'DOC'
Print the keys of the object at the path "$2" of the struct "$1", in the
order of the keys, as a JSON list. The path defaults to the struct itself.

  keys_at '{"b":1,"a":2}'  ->  ["a","b"]
DOC
keys_at() {
  @member __keys_at__object "$1" "${2:-.}" || return 1
  @keys __keys_at__keys "$__keys_at__object" || return 1
  json_of "$__keys_at__keys"
}

: <<'DOC'
Print the keys of the object at the path "$2" of the struct "$1", in the
order of the keys, with a comma between them. The path defaults to the
struct itself.

  key_names '{"b":1,"a":2}'  ->  a,b
DOC
key_names() {
  @member __key_names__object "$1" "${2:-.}" || return 1
  @keys __key_names__keys "$__key_names__object" || return 1
  @join __key_names__out "$__key_names__keys" , || return 1
  println "$__key_names__out"
}

: <<'DOC'
Print true when the object at the path "$2" of the struct "$1" has a
member under the key "$3", whatever its value, and false otherwise.

  has_member '{"engine":{"coverage":null}}' .engine coverage  ->  true
DOC
has_member() {
  @member __has_member__object "$1" "$2" || return 1
  @keys __has_member__keys "$__has_member__object" || return 1
  @join __has_member__lines "$__has_member__keys" '
' || return 1
  if printf '%s\n' "$__has_member__lines" | grep -qxF -- "$3"; then
    println true
  else
    println false
  fi
}

: <<'DOC'
Print, as a JSON list, the value at the path "$2" inside each element of
the list that the struct "$1" is, null where an element holds nothing
there.

  plucked '[{"id":1},{"id":2}]' .id  ->  [1,2]
DOC
plucked() {
  @pluck __plucked__values "$1" "$2" || return 1
  json_of "$__plucked__values"
}

: <<'DOC'
Print, as compact JSON, an object of the members of the struct "$1" under
the keys after it, in the order the keys are given, a member the struct
does not have as null.

  picked '{"reason":"x","mode":"selected","extra":1}' mode reason  ->  {"mode":"selected","reason":"x"}
DOC
picked() {
  __picked__struct="$1"
  shift
  @obj __picked__object
  for __picked__key in "$@"; do
    @member __picked__value "$__picked__struct" ".\"$__picked__key\"" || return 1
    @set __picked__object "$__picked__object" ".\"$__picked__key\"" "$__picked__value" || return 1
  done
  json_of "$__picked__object"
}

: <<'DOC'
Print, as compact JSON, an object built from the struct "$1": each pair
after it is the name of a member and the path of its value in the struct,
null where the path holds nothing.

  shaped '{"run":{"status":"passed"},"suites":[{"status":"failed"}]}' run .run.status suite '.suites[0].status'
    ->  {"run":"passed","suite":"failed"}
DOC
shaped() {
  __shaped__struct="$1"
  shift
  @obj __shaped__object
  while [ "$#" -ge 2 ]; do
    @member __shaped__value "$__shaped__struct" "$2" || return 1
    @set __shaped__object "$__shaped__object" ".\"$1\"" "$__shaped__value" || return 1
    shift 2
  done
  json_of "$__shaped__object"
}

: <<'DOC'
Print, as compact JSON, the struct "$1" with values put in it. Each pair
after it is a path and the JSON value to put there.

  struct_with '{"a":1}' .b '"x"' .c.d 2  ->  {"a":1,"b":"x","c":{"d":2}}
DOC
struct_with() {
  __struct_with__struct="$1"
  shift
  while [ "$#" -ge 2 ]; do
    @set __struct_with__struct "$__struct_with__struct" "$1" "$2" || return 1
    shift 2
  done
  json_of "$__struct_with__struct"
}

: <<'DOC'
Print, as compact JSON, the struct "$1" without the members of the object
at the path "$2" that are under the keys after it.

  struct_without '{"areas":{"docs":{},"lib":{}}}' .areas docs  ->  {"areas":{"lib":{}}}
  struct_without '{"a":1,"b":2,"c":3}' . b c                   ->  {"a":1}
DOC
struct_without() {
  __struct_without__struct="$1"
  __struct_without__path="$2"
  shift 2
  if [ "$__struct_without__path" = . ]; then
    @without __struct_without__out "$__struct_without__struct" "$@" || return 1
  else
    @member __struct_without__parent "$__struct_without__struct" "$__struct_without__path" || return 1
    @without __struct_without__parent "$__struct_without__parent" "$@" || return 1
    @set __struct_without__out "$__struct_without__struct" "$__struct_without__path" "$__struct_without__parent" || return 1
  fi
  json_of "$__struct_without__out"
}

: <<'DOC'
Print the elements of the list that the struct "$1" is, as text, in byte
order, with the separator "$2" between them. With the word unique after
the separator, each text is printed once.

  sorted_join '["b","a","b"]' ,          ->  a,b,b
  sorted_join '["b","a","b"]' , unique   ->  a,b
DOC
sorted_join() {
  @println "$1" | LC_ALL=C sort ${3:+-u} | paste -sd "$2" -
}

: <<'DOC'
Print, as compact JSON, an object for each element of the list that the
struct "$1" is, as picked prints one: its members under the keys after the
list, in the order the keys are given.

  picked_each '[{"suite":"unit","n":1,"x":0},{"suite":"e2e","n":2}]' suite n
    ->  [{"suite":"unit","n":1},{"suite":"e2e","n":2}]
DOC
picked_each() {
  __picked_each__list="$1"
  shift
  @len __picked_each__count "$__picked_each__list" || return 1
  @arr __picked_each__out
  __picked_each__at=0
  while [ "$__picked_each__at" -lt "$__picked_each__count" ]; do
    @member __picked_each__element "$__picked_each__list" ".[$__picked_each__at]" || return 1
    __picked_each__one="$(picked "$__picked_each__element" "$@")" || return 1
    @push __picked_each__out "$__picked_each__out" "$__picked_each__one" || return 1
    __picked_each__at=$((__picked_each__at + 1))
  done
  json_of "$__picked_each__out"
}

: <<'DOC'
Print the name of the type of the value at the path "$2" of the struct
"$1": object, array, string, number, boolean or null.

  type_at '{"variables":{}}' .variables  ->  object
DOC
type_at() {
  @member __type_at__value "$1" "$2" || return 1
  @typeof __type_at__out "$__type_at__value"
  println "$__type_at__out"
}

: <<'DOC'
Write the JSON file "$1" to the file "$2" with values put in it. Each pair
after the two files is a path and the JSON value to put there. The two
files may be the same file.

  json_file_with manifest.fixture.json "$PROJ/manifest.json" .org '"ksoft"' '."version-format"' '"counter"'
DOC
json_file_with() {
  __json_file_with__to="$2"
  __json_file_with__struct="$(cat "$1")" || return 1
  shift 2

  while [ "$#" -ge 2 ]; do
    @set __json_file_with__struct "$__json_file_with__struct" "$1" "$2" || return 1
    shift 2
  done
  @dump __json_file_with__text "$__json_file_with__struct" || return 1
  printf '%s\n' "$__json_file_with__text" > "$__json_file_with__to"
}

: <<'DOC'
Write the JSON file "$1" to the file "$2" without the members under the
keys after them. The two files may be the same file.

  json_file_without "$WORK/manifest.json" "$WORK/manifest.json" latest default-channel
DOC
json_file_without() {
  __json_file_without__to="$2"
  __json_file_without__struct="$(cat "$1")" || return 1
  shift 2

  @without __json_file_without__struct "$__json_file_without__struct" "$@" || return 1
  @dump __json_file_without__text "$__json_file_without__struct" || return 1
  printf '%s\n' "$__json_file_without__text" > "$__json_file_without__to"
}

: <<'DOC'
Assert that $output, read as a struct, spells the JSON "$1".

  run @arr a b
  assert_struct '["a","b"]'
DOC
assert_struct() {
  assert_equal "$(json_of "$output")" "$1"
}

: <<'DOC'
Print "$1" as the pretty-printed JSON it spells when it is one struct, and
as it is otherwise. A golden transcript writes each answer through this, so
the transcript holds the same JSON whichever backend printed the struct and
however that backend spelled it, while an answer that is text stays as the
call printed it.

  document_as_json "$(@obj .k 1)"  ->  the object, pretty-printed
  document_as_json 'done'          ->  done
DOC
document_as_json() {
  if @dump __document_as_json__text "$1" 2>/dev/null; then
    printf '%s\n' "$__document_as_json__text"
  else
    printf '%s\n' "$1"
  fi
}
