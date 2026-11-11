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
