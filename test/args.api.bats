#!/usr/bin/env bats
# Covers lib/args/api.sh: the questions a parser asks about one token of argv,
# and about how many are left.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/args/api.sh"
}

@test "args_is_flag: a long or short option is a flag" {
  assert_equal "$(args_is_flag --workspace)" true
  assert_equal "$(args_is_flag -h)" true
}

@test "args_is_flag: a bare word is not a flag" {
  assert_equal "$(args_is_flag 1.2.3)" false
  assert_equal "$(args_is_flag review)" false
}

@test "args_is_flag: the end of argv is not a flag" {
  assert_equal "$(args_is_flag "")" false
  assert_equal "$(args_is_flag)" false
}

@test "args_is_flag: a lone dash reads as a flag" {
  assert_equal "$(args_is_flag -)" true
}

@test "args_is_positional: a bare word is positional" {
  assert_equal "$(args_is_positional 1.2.3)" true
  assert_equal "$(args_is_positional review)" true
}

@test "args_is_positional: a flag belongs to the parser's next turn" {
  assert_equal "$(args_is_positional --push)" false
}

@test "args_is_positional: the end of argv is not a value" {
  assert_equal "$(args_is_positional "")" false
  assert_equal "$(args_is_positional)" false
}

@test "args_has_value: a flag with a token after it has a value" {
  assert_equal "$(args_has_value --crate demo)" true
  assert_equal "$(args_has_value --crate demo 1.2.3)" true
}

@test "args_has_value: a flag standing last has none" {
  assert_equal "$(args_has_value --crate)" false
}

@test "args_has_value: an empty token still counts as given" {
  assert_equal "$(args_has_value --crate "")" true
}

@test "args_empty: an exhausted argv is empty" {
  assert_equal "$(args_empty)" true
}

@test "args_empty: any token means argv is not empty" {
  assert_equal "$(args_empty review)" false
  assert_equal "$(args_empty --push demo)" false
}

@test "args_empty: an empty token still counts as a token" {
  assert_equal "$(args_empty "")" false
}
