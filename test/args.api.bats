#!/usr/bin/env bats
# Covers lib/args/api.sh and lib/args/lines.sh: the questions a parser asks
# about one token of argv, about how many are left, and calling a function
# with the pieces of a text as its arguments.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/args/api.sh"
}

@test "args__is_flag: a long or short option is a flag" {
  assert_equal "$(args__is_flag --workspace)" true
  assert_equal "$(args__is_flag -h)" true
}

@test "args__is_flag: a bare word is not a flag" {
  assert_equal "$(args__is_flag 1.2.3)" false
  assert_equal "$(args__is_flag review)" false
}

@test "args__is_flag: the end of argv is not a flag" {
  assert_equal "$(args__is_flag "")" false
  assert_equal "$(args__is_flag)" false
}

@test "args__is_flag: a lone dash reads as a flag" {
  assert_equal "$(args__is_flag -)" true
}

@test "args__is_positional: a bare word is positional" {
  assert_equal "$(args__is_positional 1.2.3)" true
  assert_equal "$(args__is_positional review)" true
}

@test "args__is_positional: a flag belongs to the parser's next turn" {
  assert_equal "$(args__is_positional --push)" false
}

@test "args__is_positional: the end of argv is not a value" {
  assert_equal "$(args__is_positional "")" false
  assert_equal "$(args__is_positional)" false
}

@test "args__has_value: a flag with a token after it has a value" {
  assert_equal "$(args__has_value --crate demo)" true
  assert_equal "$(args__has_value --crate demo 1.2.3)" true
}

@test "args__has_value: a flag standing last has none" {
  assert_equal "$(args__has_value --crate)" false
}

@test "args__has_value: an empty token still counts as given" {
  assert_equal "$(args__has_value --crate "")" true
}

@test "args__empty: an exhausted argv is empty" {
  assert_equal "$(args__empty)" true
}

@test "args__empty: any token means argv is not empty" {
  assert_equal "$(args__empty review)" false
  assert_equal "$(args__empty --push demo)" false
}

@test "args__empty: an empty token still counts as a token" {
  assert_equal "$(args__empty "")" false
}

@test "args__require_value: a flag with a value passes quietly" {
  run args__require_value --url http://localhost:3000
  assert_success
  assert_output ""
}

@test "args__require_value: a flag standing last is named" {
  run args__require_value --url
  assert_failure
  assert_output --partial "Missing value for --url"
}

@test "args__field_of: a flag names its field" {
  assert_equal "$(args__field_of --url)" ".url"
  assert_equal "$(args__field_of --ready-in)" ".ready_in"
  assert_equal "$(args__field_of --frame-seconds)" ".frame_seconds"
}

@test "args__problem_unless: a true answer leaves the problems as they came" {
  @arr empty
  @true yes
  problems="$(args__problem_unless "$empty" "$yes" "--url is required")"

  @len count "$problems"
  assert_equal "$count" 0
}

@test "args__problem_unless: any other answer notes the problem" {
  @arr empty
  @false no
  problems="$(args__problem_unless "$empty" "$no" "--url is required")"
  problems="$(args__problem_unless "$problems" "" "--width is pixels")"

  @len count "$problems"
  assert_equal "$count" 2
  @get first "$problems" '.[0]'
  assert_equal "$first" "--url is required"
  @get second "$problems" '.[1]'
  assert_equal "$second" "--width is pixels"
}

@test "args__refuse: no problems is a quiet success" {
  @arr empty
  run args__refuse "$empty"
  assert_success
  assert_output ""
}

@test "args__refuse: names every problem and fails" {
  @arr empty
  @false no
  problems="$(args__problem_unless "$empty" "$no" "--url is required")"
  @false no
  problems="$(args__problem_unless "$problems" "$no" "--width is pixels")"

  run args__refuse "$problems"
  assert_failure
  assert_output --partial "--url is required"
  assert_output --partial "--width is pixels"
}

@test "args__call_with_lines: one argument per line, after the leading ones, spaces and globs intact" {
  count() { printf '%s\n' "$#"; }
  run args__call_with_lines count "$(printf 'a b\n*\nc')" lead
  assert_output "4"

  second() { printf '%s\n' "$2"; }
  run args__call_with_lines second "$(printf 'a b\n*')" lead
  assert_output "a b"

  run args__call_with_lines count "" lead
  assert_output "1"
}

@test "args__call_with_lines: a caller with IFS unset gets it back unset, and one with IFS set gets it back as it was" {
  count() { printf '%s\n' "$#"; }
  unset IFS
  args__call_with_lines count "$(printf 'a b\nc')" > /dev/null
  [ -z "${IFS+set}" ]

  IFS=':'
  args__call_with_lines count "$(printf 'a b\nc')" > /dev/null
  assert_equal "$IFS" ':'
  unset IFS
}

@test "args__call_with_fields: one argument per field, an empty field kept in its place, a trailing one dropped, and globs intact" {
  count() { printf '%s\n' "$#"; }
  run args__call_with_fields count 'a||c|' '|' lead
  assert_output "4"

  third() { printf '%s\n' "$3"; }
  run args__call_with_fields count 'a b|*' '|' lead
  assert_output "3"
  run args__call_with_fields third 'a b|*' '|' lead
  assert_output "*"

  run args__call_with_fields count '' '|' lead
  assert_output "1"
}

@test "args__flag_with_value: appends the flag and its value when the value is set" {
  @arr empty
  assert_equal "$(json_of "$(args__flag_with_value "$empty" --registry crates-io)")" '["--registry","crates-io"]'
}

@test "args__flag_with_value: leaves the flags alone when the value is empty" {
  @arr names --dry-run
  assert_equal "$(json_of "$(args__flag_with_value "$names" --registry '')")" '["--dry-run"]'
}

@test "args__flag_with_value: keeps a value that only looks like a struct as the string it is" {
  @arr empty
  assert_equal "$(json_of "$(args__flag_with_value "$empty" --threshold 20)")" '["--threshold","20"]'
}

@test "args__flag_when_set: appends the flag alone when its setting is set" {
  @arr empty
  assert_equal "$(json_of "$(args__flag_when_set "$empty" --dry-run true)")" '["--dry-run"]'
}

@test "args__flag_when_set: leaves the flags alone when its setting is empty" {
  @arr names --registry x
  assert_equal "$(json_of "$(args__flag_when_set "$names" --dry-run '')")" '["--registry","x"]'
}
