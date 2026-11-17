#!/usr/bin/env bats
# lib/intake: the tracker the declaration names, the declared list, and the
# facade that forwards each method to the tracker's plugin, with linear's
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
  assert_struct "[]"

  printf 'intakes:\n  - address: docs@example.com\n    team: ASK\n' > "$TEST_PROJ/.ops/config/intake.yaml"
  run intake__declared
  assert_success
  @get address "$output" '.[0].address'
  assert_equal "$address" "docs@example.com"
}

@test "names: lists the loaded trackers, linear first" {
  run intake__names
  assert_success
  @arr names linear
  assert_output "$names"
}

@test "ready, read, drift, create, update and entry forward to the tracker named" {
  function linear__intake__ready() { echo "ran linear__intake__ready"; }
  function linear__intake__get() { echo "ran linear__intake__get $1"; }
  function linear__intake__drift() { echo "ran linear__intake__drift $1 $2"; }
  function linear__intake__create() { @obj __linear__intake__create__out '.id' in-1 '.address' gen@intake '.extra' x; println "$__linear__intake__create__out"; }
  function linear__intake__update() { @obj __linear__intake__update__out '.id' "$1" '.address' gen@intake '.extra' x; println "$__linear__intake__update__out"; }
  export -f linear__intake__ready linear__intake__get linear__intake__drift linear__intake__create linear__intake__update

  run intake__ready linear
  assert_output "ran linear__intake__ready"
  run intake__read linear in-1
  assert_output "ran linear__intake__get in-1"
  run intake__drift linear existing input
  assert_output "ran linear__intake__drift existing input"
  @obj team_id ".teamId" t
  run intake__create linear "$team_id"
  @get id "$output" '.id'
  assert_equal "$id" "in-1"
  @get address "$output" '.address'
  assert_equal "$address" "gen@intake"
  @get extra "$output" '.extra' none
  assert_equal "$extra" "none"
  @obj team_id ".teamId" t
  run intake__update linear in-1 "$team_id"
  @get output_id "$output" '.id'
  assert_equal "$output_id" "in-1"
  @obj first ".id" in-2 ".address" a@b ".enabled" true
  run intake__entry linear "$first"
  @get first "$output" '.id'
  assert_equal "$first" "in-2"
  @get enabled "$output" '.enabled' none
  assert_equal "$enabled" "none"
}

@test "input: resolves the team and the template through the tracker, and the key reaches it as the options" {
  @obj template '.id' tpl-1 '.name' 'Docs feedback'
  function linear__intake__team() { @get token "$2" '.token'; @arr nodes "$template"; @obj templates '.nodes' "$nodes"; echo "team $1 $token" >> "$BATS_TEST_TMPDIR/log"; @obj __linear__intake__team__out '.id' team-1 '.key' "$1" '.templates' "$templates"; println "$__linear__intake__team__out"; }
  export -f linear__intake__team

  @obj address ".address" docs@example.com ".team" ASK ".template" "Docs feedback"
  run intake__input linear "$address"
  assert_success
  @get team_id "$output" '.teamId'
  assert_equal "$team_id" "team-1"
  @get template_id "$output" '.templateId'
  assert_equal "$template_id" "tpl-1"
  @get forwarding_email_address "$output" '.forwardingEmailAddress'
  assert_equal "$forwarding_email_address" "docs@example.com"
  run cat "$BATS_TEST_TMPDIR/log"
  assert_output 'team ASK lin_x'
}
