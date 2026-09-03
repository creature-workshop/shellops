#!/usr/bin/env bats

# Path coverage: a path's ancestors, and whether a declared path covers a
# file (lib/testing/jq/testing.jq, ancestors / covers / covered_by).

setup() {
  load helpers/json_setup.bash
}

# Runs one testing.jq def over a JSON input and prints the compact result,
# through the same -L wiring a production caller uses.
path_jq() {
  printf '%s' "$2" | jq -c -L "$SHELLOPS_DIR/lib/testing/jq" "include \"testing\"; $1"
}

@test "ancestors: lists the path and every directory above it, root first" {
  run path_jq 'ancestors' '"lib/string/api.sh"'
  assert_output '["lib","lib/string","lib/string/api.sh"]'
}

@test "ancestors: a single segment is its own only ancestor" {
  run path_jq 'ancestors' '"ops"'
  assert_output '["ops"]'
}

@test "covers: a path covers itself" {
  run path_jq 'covers("lib/string"; "lib/string")' 'null'
  assert_output 'true'
}

@test "covers: a directory covers what is under it" {
  run path_jq 'covers("lib"; "lib/string/api.sh")' 'null'
  assert_output 'true'
}

@test "covers: a shared name prefix is not coverage" {
  run path_jq 'covers("lib/string"; "lib/strings/api.sh")' 'null'
  assert_output 'false'
}

@test "covered_by: true when any path covers the file" {
  run path_jq 'covered_by(["cli", "lib/string"])' '"lib/string/api.sh"'
  assert_output 'true'
}

@test "covered_by: false when none does" {
  run path_jq 'covered_by(["cli", "lib/toml"])' '"lib/string/api.sh"'
  assert_output 'false'
}

@test "covered_by: an absent path list covers nothing" {
  run path_jq 'covered_by(null)' '"lib/string/api.sh"'
  assert_output 'false'
}
