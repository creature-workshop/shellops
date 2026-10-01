#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
}

@test "string__contains: finds substring" {
  run string__contains 'hello world' 'lo wo'
  assert_success
}

@test "string__contains: missing substring fails" {
  run string__contains 'hello world' 'xyz'
  assert_failure
}

@test "string__contains: empty substring always matches" {
  run string__contains 'hello' ''
  assert_success
}

@test "string__starts_with: matching prefix" {
  run string__starts_with 'hello world' 'hello'
  assert_success
}

@test "string__starts_with: non-matching prefix fails" {
  run string__starts_with 'hello world' 'world'
  assert_failure
}

@test "string__starts_with: empty prefix always matches" {
  run string__starts_with 'hello' ''
  assert_success
}

@test "string__ends_with: matching suffix" {
  run string__ends_with 'hello world' 'world'
  assert_success
}

@test "string__ends_with: non-matching suffix fails" {
  run string__ends_with 'hello world' 'hello'
  assert_failure
}

@test "string__ends_with: empty suffix always matches" {
  run string__ends_with 'hello' ''
  assert_success
}

@test "string__replace: plain string replacement" {
  run string__replace 'url={{u}}' '{{u}}' 'https://x.example/y?z=1'
  assert_success
  assert_output 'url=https://x.example/y?z=1'
}

@test "string__replace_json: object value uses tojson" {
  run string__replace_json 'A{{m}}B' '{{m}}' '{"k":1}'
  assert_success
  assert_output 'A{"k":1}B'
}

@test "string__replace_json: string value is raw (no extra quotes)" {
  run string__replace_json 'A{{m}}B' '{{m}}' '"x"'
  assert_success
  assert_output 'AxB'
}

@test "string__replace_json: chaining two replacements" {
  local out
  out="$(string__replace_json 'A{{a}}B{{b}}C' '{{a}}' '{"k":1}')"
  run string__replace_json "$out" '{{b}}' '"y"'
  assert_success
  assert_output 'A{"k":1}ByC'
}

@test "string__replace_json: empty marker fails" {
  run string__replace_json 'abc' '' '"x"'
  assert_failure
}

@test "string__replace_json: invalid JSON value fails" {
  run string__replace_json 'abc' '{{m}}' 'not-json'
  assert_failure
}

@test "string__replace_json: null value is valid JSON" {
  run string__replace_json 'A{{m}}B' '{{m}}' 'null'
  assert_success
  assert_output 'AnullB'
}

@test "string__replace_json: preserves empty segments at the edges" {
  run string__replace_json ',a,' ',' '"-"'
  assert_success
  assert_output '-a-'
}

@test "string__replace_json: replaces adjacent markers" {
  run string__replace_json 'a{{m}}{{m}}b' '{{m}}' '"X"'
  assert_success
  assert_output 'aXXb'
}

@test "string__replace_json: replacement containing the marker does not recurse" {
  run string__replace_json 'a{{m}}b' '{{m}}' '"{{m}}!"'
  assert_success
  assert_output 'a{{m}}!b'
}

@test "string__replace_file: reads file and replaces" {
  local f
  f="$(mktemp)"
  printf 'X{{m}}Y\n' > "$f"
  run string__replace_file "$f" '{{m}}' '42'
  rm -f "$f"
  assert_success
  assert_output 'X42Y'
}

@test "string__replace_file: missing file fails" {
  run string__replace_file "/no/such/file" '{{m}}' '"x"'
  assert_failure
}

@test "string__tab: prints one tab and nothing else" {
  assert_equal "$(string__tab | od -An -c | tr -d ' ')" '\t'
}

@test "string__trim_newlines: drops trailing newlines" {
  run string__trim_newlines "$(printf 'keep\n\n')"
  assert_success
  assert_output "keep"
}

@test "string__trim_newlines: leaves interior newlines" {
  run string__trim_newlines "$(printf 'a\nb\n')"
  assert_success
  assert_output "$(printf 'a\nb')"
}
