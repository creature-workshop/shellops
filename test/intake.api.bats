#!/usr/bin/env bats
# lib/intake: the tracker the declaration names, the declared list, and the
# facade that forwards each role to the tracker's plugin, with linear's
# library stubbed.
#
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/intake/api.sh"
  TEST_PROJ="$(mktemp -d)"
  mkdir -p "$TEST_PROJ/.ops/config"
  export PROJ="$TEST_PROJ"
  export LINEAR_API_KEY=lin_x
}

teardown() {
  rm -rf "$TEST_PROJ"
}

@test "system: linear when the declaration names none, the declared tracker lowercased, and a failure naming the trackers there are for an unknown one" {
  run intake__system
  assert_success
  assert_output "linear"

  printf 'system: Linear\nintakes: []\n' > "$TEST_PROJ/.ops/config/intake.yaml"
  run intake__system
  assert_success
  assert_output "linear"

  printf 'system: jira\nintakes: []\n' > "$TEST_PROJ/.ops/config/intake.yaml"
  run intake__system
  assert_failure
  assert_output --partial "jira"
  assert_output --partial "linear"
}

@test "declared: the list under intakes, and the empty array when the repository declares none" {
  run intake__declared
  assert_success
  assert_output "[]"

  printf 'intakes:\n  - address: docs@example.com\n    team: ASK\n' > "$TEST_PROJ/.ops/config/intake.yaml"
  run intake__declared
  assert_success
  assert_equal "$(@get "$output" '.[0].address')" "docs@example.com"
}

@test "names: lists the loaded trackers, linear first" {
  run intake__names
  assert_success
  assert_output "$(@arr linear)"
}

@test "ready, read, drift, create, update and entry forward to the tracker named" {
  function linear__intake__ready() { echo "ran linear__intake__ready"; }
  function linear__intake__get() { echo "ran linear__intake__get $1"; }
  function linear__intake__drift() { echo "ran linear__intake__drift $1 $2"; }
  function linear__intake__create() { @obj '.id' in-1 '.address' gen@intake '.extra' x; }
  function linear__intake__update() { @obj '.id' "$1" '.address' gen@intake '.extra' x; }
  export -f linear__intake__ready linear__intake__get linear__intake__drift linear__intake__create linear__intake__update

  run intake__ready linear
  assert_output "ran linear__intake__ready"
  run intake__read linear in-1
  assert_output "ran linear__intake__get in-1"
  run intake__drift linear existing input
  assert_output "ran linear__intake__drift existing input"
  run intake__create linear "$(@obj ".teamId" t)"
  assert_equal "$(@get "$output" '.id')" "in-1"
  assert_equal "$(@get "$output" '.address')" "gen@intake"
  assert_equal "$(@get "$output" '.extra' none)" "none"
  run intake__update linear in-1 "$(@obj ".teamId" t)"
  assert_equal "$(@get "$output" '.id')" "in-1"
  run intake__entry linear "$(@obj ".id" in-2 ".address" a@b ".enabled" true)"
  assert_equal "$(@get "$output" '.id')" "in-2"
  assert_equal "$(@get "$output" '.enabled' none)" "none"
}

@test "input: resolves the team and the template through the tracker, and the key reaches it as the options" {
  function linear__intake__team() { echo "team $1 $(@get "$2" '.token')" >> "$BATS_TEST_TMPDIR/log"; @obj '.id' team-1 '.key' "$1" '.templates' "$(@obj '.nodes' "$(@arr "$(@obj '.id' tpl-1 '.name' 'Docs feedback')")")"; }
  export -f linear__intake__team

  run intake__input linear "$(@obj ".address" docs@example.com ".team" ASK ".template" "Docs feedback")"
  assert_success
  assert_equal "$(@get "$output" '.teamId')" "team-1"
  assert_equal "$(@get "$output" '.templateId')" "tpl-1"
  assert_equal "$(@get "$output" '.forwardingEmailAddress')" "docs@example.com"
  run cat "$BATS_TEST_TMPDIR/log"
  assert_output 'team ASK lin_x'
}
