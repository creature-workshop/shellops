#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
}

# ==========================================================================
# string_contains
# ==========================================================================

@test "string_contains: finds substring" {
  run string_contains 'hello world' 'lo wo'
  assert_success
}

@test "string_contains: missing substring fails" {
  run string_contains 'hello world' 'xyz'
  assert_failure
}

@test "string_contains: empty substring always matches" {
  run string_contains 'hello' ''
  assert_success
}

# ==========================================================================
# string_starts_with
# ==========================================================================

@test "string_starts_with: matching prefix" {
  run string_starts_with 'hello world' 'hello'
  assert_success
}

@test "string_starts_with: non-matching prefix fails" {
  run string_starts_with 'hello world' 'world'
  assert_failure
}

@test "string_starts_with: empty prefix always matches" {
  run string_starts_with 'hello' ''
  assert_success
}

# ==========================================================================
# string_ends_with
# ==========================================================================

@test "string_ends_with: matching suffix" {
  run string_ends_with 'hello world' 'world'
  assert_success
}

@test "string_ends_with: non-matching suffix fails" {
  run string_ends_with 'hello world' 'hello'
  assert_failure
}

@test "string_ends_with: empty suffix always matches" {
  run string_ends_with 'hello' ''
  assert_success
}

# ==========================================================================
# string_replace
# ==========================================================================

@test "string_replace: plain string replacement" {
  run string_replace 'url={{u}}' '{{u}}' 'https://x.example/y?z=1'
  assert_success
  assert_output 'url=https://x.example/y?z=1'
}

# ==========================================================================
# string_replace_json
# ==========================================================================

@test "string_replace_json: object value uses tojson" {
  run string_replace_json 'A{{m}}B' '{{m}}' '{"k":1}'
  assert_success
  assert_output 'A{"k":1}B'
}

@test "string_replace_json: string value is raw (no extra quotes)" {
  run string_replace_json 'A{{m}}B' '{{m}}' '"x"'
  assert_success
  assert_output 'AxB'
}

@test "string_replace_json: chaining two replacements" {
  local out
  out="$(string_replace_json 'A{{a}}B{{b}}C' '{{a}}' '{"k":1}')"
  run string_replace_json "$out" '{{b}}' '"y"'
  assert_success
  assert_output 'A{"k":1}ByC'
}

@test "string_replace_json: empty marker fails" {
  run string_replace_json 'abc' '' '"x"'
  assert_failure
}

@test "string_replace_json: invalid JSON value fails" {
  run string_replace_json 'abc' '{{m}}' 'not-json'
  assert_failure
}

@test "string_replace_json: null value is valid JSON" {
  run string_replace_json 'A{{m}}B' '{{m}}' 'null'
  assert_success
  assert_output 'AnullB'
}

@test "string_replace_json: preserves empty segments at the edges" {
  run string_replace_json ',a,' ',' '"-"'
  assert_success
  assert_output '-a-'
}

@test "string_replace_json: replaces adjacent markers" {
  run string_replace_json 'a{{m}}{{m}}b' '{{m}}' '"X"'
  assert_success
  assert_output 'aXXb'
}

@test "string_replace_json: replacement containing the marker does not recurse" {
  run string_replace_json 'a{{m}}b' '{{m}}' '"{{m}}!"'
  assert_success
  assert_output 'a{{m}}!b'
}

# ==========================================================================
# string_replace_file
# ==========================================================================

@test "string_replace_file: reads file and replaces" {
  local f
  f="$(mktemp)"
  printf 'X{{m}}Y\n' > "$f"
  run string_replace_file "$f" '{{m}}' '42'
  rm -f "$f"
  assert_success
  assert_output 'X42Y'
}

@test "string_replace_file: missing file fails" {
  run string_replace_file "/no/such/file" '{{m}}' '"x"'
  assert_failure
}

# ==========================================================================
# string_trim_newlines
# ==========================================================================

@test "string_trim_newlines: drops trailing newlines" {
  run string_trim_newlines "$(printf 'keep\n\n')"
  assert_success
  assert_output "keep"
}

@test "string_trim_newlines: leaves interior newlines" {
  run string_trim_newlines "$(printf 'a\nb\n')"
  assert_success
  assert_output "$(printf 'a\nb')"
}
