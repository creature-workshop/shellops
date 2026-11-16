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
  @get at1 "$output" '.[0].address'
  assert_equal "$at1" "docs@example.com"
}

@test "names: lists the loaded trackers, linear first" {
  run intake__names
  assert_success
  @arr at2 linear
  assert_output "$at2"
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
  @obj at3 ".teamId" t
  run intake__create linear "$at3"
  @get at4 "$output" '.id'
  assert_equal "$at4" "in-1"
  @get at5 "$output" '.address'
  assert_equal "$at5" "gen@intake"
  @get at6 "$output" '.extra' none
  assert_equal "$at6" "none"
  @obj at7 ".teamId" t
  run intake__update linear in-1 "$at7"
  @get at8 "$output" '.id'
  assert_equal "$at8" "in-1"
  @obj at9 ".id" in-2 ".address" a@b ".enabled" true
  run intake__entry linear "$at9"
  @get at10 "$output" '.id'
  assert_equal "$at10" "in-2"
  @get at11 "$output" '.enabled' none
  assert_equal "$at11" "none"
}

@test "input: resolves the team and the template through the tracker, and the key reaches it as the options" {
  @obj at13 '.id' tpl-1 '.name' 'Docs feedback'
  function linear__intake__team() { @get at12 "$2" '.token'; @arr at14 "$at13"; @obj at15 '.nodes' "$at14"; echo "team $1 $at12" >> "$BATS_TEST_TMPDIR/log"; @obj __linear__intake__team__out '.id' team-1 '.key' "$1" '.templates' "$at15"; println "$__linear__intake__team__out"; }
  export -f linear__intake__team

  @obj at16 ".address" docs@example.com ".team" ASK ".template" "Docs feedback"
  run intake__input linear "$at16"
  assert_success
  @get at17 "$output" '.teamId'
  assert_equal "$at17" "team-1"
  @get at18 "$output" '.templateId'
  assert_equal "$at18" "tpl-1"
  @get at19 "$output" '.forwardingEmailAddress'
  assert_equal "$at19" "docs@example.com"
  run cat "$BATS_TEST_TMPDIR/log"
  assert_output 'team ASK lin_x'
}
