#!/usr/bin/env bats

# Pathname arithmetic: the name after the last slash, and its stem
# (lib/testing/jq/testing.jq, basename / stem).

setup() {
  load helpers/json_setup.bash
}

# Runs one testing.jq def over a JSON input and prints the compact result,
# through the same -L wiring a production caller uses.
path_jq() {
  printf '%s' "$2" | jq -c -L "$SHELLOPS_DIR/lib/testing/jq" "include \"testing\"; $1"
}

@test "basename: takes everything after the last slash" {
  run path_jq 'basename' '"lib/string/api.sh"'
  assert_output '"api.sh"'
}

@test "basename: a name with no slash is itself" {
  run path_jq 'basename' '"api.sh"'
  assert_output '"api.sh"'
}

@test "stem: drops only the final extension" {
  run path_jq 'stem' '"test/string.api.bats"'
  assert_output '"string.api"'
}

@test "stem: an extensionless name is unchanged" {
  run path_jq 'stem' '"lib/testing/README"'
  assert_output '"README"'
}
