#!/usr/bin/env bash

: <<'DOC'
Comparing a struct with the JSON it spells, whichever backend printed it.
DOC

: <<'DOC'
Print the compact JSON spelling of the struct "$1".

A struct's text belongs to the live backend: JSON under jq and awk, a SILT
document under silt. A test that compares a struct to a JSON literal reads
the struct through this function, so the comparison holds on every backend.

  json_of "$(@arr a b)"  ->  ["a","b"]
DOC
json_of() {
  @dump __json_of__out "$1"
  println "$__json_of__out" | jq -c '.'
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
