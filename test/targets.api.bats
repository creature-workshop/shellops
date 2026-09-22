#!/usr/bin/env bats
# Covers lib/targets/api.sh: the target kind, forge-branch as the plugin
# shellops ships, the kind a target names, reaching one target and a list of
# them through the plugin the kind names, and a target of another kind
# loaded from a fixture.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/targets/api.sh"
}

load_fixture_targets() {
  cp "$TEST_DIR/fixtures/targets/datacenter.target.op.sh" "$BATS_TEST_TMPDIR/"
  targets__load_targets "$BATS_TEST_TMPDIR"
}

datacenter() {
  @obj '.kind' datacenter '.datacenter' "$1" '.platform' aws
}

@test "targets__names: every target plugin under lib, forge-branch among them" {
  run targets__names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/lib" -name '*.target.op.sh' | wc -l)"
  assert_output --partial '"forge-branch"'
}

@test "every target plugin answers the required role, reach" {
  __missing=""
  for __name in $(@join "$(targets__names)" ' '); do
    command -v "$(kinds__fn "$__name" reach)" > /dev/null 2>&1 \
      || __missing="$__missing $__name"
  done
  assert_equal "$__missing" ""
}

@test "targets__kind_of: the plugin a target names" {
  run targets__kind_of "$(@obj '.kind' forge-branch '.branch' staging)"
  assert_success
  assert_output forge-branch
}

@test "targets__kind_of: a target naming no kind, or one no plugin is registered under, is refused" {
  run targets__kind_of "$(@obj '.branch' staging)"
  assert_failure
  assert_output --partial "a target names its kind, and this one does not"

  run targets__kind_of "$(@obj '.kind' balloon)"
  assert_failure
  assert_output --partial "Unknown target: balloon"
}

@test "targets__reach: reaches a target through the plugin its kind names" {
  load_fixture_targets

  run targets__reach "$(datacenter us-east-2)" abc123
  assert_success
  assert_output --partial "Deployed abc123 to us-east-2 on aws."
}

@test "targets__reach: a target of no known kind is refused before any plugin runs" {
  run targets__reach "$(@obj '.kind' balloon)" abc123
  assert_failure
  assert_output --partial "Unknown target: balloon"
}

@test "targets__reach_all: every target in order, and an empty list at once" {
  load_fixture_targets

  run targets__reach_all "$(@arr "$(datacenter us-east-2)" "$(datacenter fra1)")" abc123
  assert_success
  assert_line --index 0 --partial "Deployed abc123 to us-east-2 on aws."
  assert_line --index 1 --partial "Deployed abc123 to fra1 on aws."

  run targets__reach_all "$(@arr)" abc123
  assert_success
  assert_output ""
}

@test "targets__reach_all: a refused target stops the ones after it" {
  load_fixture_targets

  run targets__reach_all "$(@arr "$(@obj '.kind' datacenter '.platform' aws)" "$(datacenter fra1)")" abc123
  assert_failure
  assert_output --partial "a target names its datacenter, and this one does not"
  refute_output --partial "Deployed"
}

@test "targets__describe: one line per plugin, name then summary" {
  run targets__describe
  assert_success
  assert_line --partial "forge-branch"
  assert_line --partial "A branch on a forge"
}
