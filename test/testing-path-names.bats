#!/usr/bin/env bats

# Pathname arithmetic: the name after the last slash, and its stem
# (lib/testing/testing.awk, base_name / stem).

setup() {
  load helpers/json_setup.bash
  load helpers/testing_rules.bash
}

@test "base_name: takes everything after the last slash" {
  run testing_rule base_name '["lib/string/api.sh"]'
  assert_output '"api.sh"'
}

@test "base_name: a name with no slash is itself" {
  run testing_rule base_name '["api.sh"]'
  assert_output '"api.sh"'
}

@test "stem: drops only the final extension" {
  run testing_rule stem '["test/string.api.bats"]'
  assert_output '"string.api"'
}

@test "stem: an extensionless name is unchanged" {
  run testing_rule stem '["lib/testing/README"]'
  assert_output '"README"'
}
