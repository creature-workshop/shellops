#!/usr/bin/env bats

# Path coverage: a path's ancestors, and whether a declared path covers a
# file (lib/testing/testing.awk, ancestors / covers / covered_by).

setup() {
  load helpers/json_setup.bash
  load helpers/testing_rules.bash
}

@test "ancestors: lists the path and every directory above it, root first" {
  run testing_rule ancestors '["lib/string/api.sh"]'
  assert_struct '["lib","lib/string","lib/string/api.sh"]'
}

@test "ancestors: a single segment is its own only ancestor" {
  run testing_rule ancestors '["ops"]'
  assert_struct '["ops"]'
}

@test "covers: a path covers itself" {
  run testing_rule covers '["lib/string", "lib/string"]'
  assert_output 'true'
}

@test "covers: a directory covers what is under it" {
  run testing_rule covers '["lib", "lib/string/api.sh"]'
  assert_output 'true'
}

@test "covers: a shared name prefix is not coverage" {
  run testing_rule covers '["lib/string", "lib/strings/api.sh"]'
  assert_output 'false'
}

@test "covered_by: true when any path covers the file" {
  run testing_rule covered_by '[["cli", "lib/string"], "lib/string/api.sh"]'
  assert_output 'true'
}

@test "covered_by: false when none does" {
  run testing_rule covered_by '[["cli", "lib/toml"], "lib/string/api.sh"]'
  assert_output 'false'
}

@test "covered_by: an absent path list covers nothing" {
  run testing_rule covered_by '[null, "lib/string/api.sh"]'
  assert_output 'false'
}
