#!/usr/bin/env bats
# Covers lib/lint/public_name.awk through lint__public_name: a public name
# begins with its file's module path.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/lint/public_name.sh"

  ROOT="$TEST_DIR/fixtures/lint/public-name"
}

@test "lint__public_name: a public name that skips its module path is a finding" {
  run lint__public_name "$(@obj)" "$ROOT/lib/testing/selectors/areas/short.sh"

  assert_failure
  assert_output --partial "short.sh:1: public name testing_selectors_areas_attach does not begin with testing__selectors__areas__"
  assert_output --partial "short.sh:9: public name testing__selectors__areas__api__attach spells api, the module's own file, as a segment"
  refute_output --partial "short.sh:5:"
}

@test "lint__public_name: a call of another module's public name is clean" {
  run lint__public_name "$(@obj)" "$ROOT/lib/testing/selectors/trace/caller.sh"

  assert_success
  assert_output ""
}

@test "lint__public_name: an entrypoint carries no module path" {
  run lint__public_name "$(@obj)" "$ROOT/cli/main.sh"

  assert_success
  assert_output ""
}

@test "lint__public_name: a heredoc, an allow mark and an owned enum are clean" {
  run lint__public_name "$(@obj)" "$ROOT/lib/testing/trace/held.sh"

  assert_failure
  assert_output --partial "held.sh:14: public name TRACE_LEVEL does not begin with testing__trace__"
  refute_output --partial "held.sh:2:"
  refute_output --partial "held.sh:5:"
  refute_output --partial "held.sh:9:"
  refute_output --partial "held.sh:13:"
}
