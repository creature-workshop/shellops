#!/usr/bin/env bats
# Covers the landing queue's tick logic (lib/scheduler/_landing.sh, reached
# through lib/scheduler/api.sh): from one snapshot of the forge, which merge
# requests are in the queue, which is the head, and the actions one tick
# takes, each with the rule that fired and the facts it read. Every case is
# a fixture snapshot (lib/scheduler/fixtures.sh), and the unchanged-forge
# case yields nothing.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/scheduler/api.sh"
  import "$SHELLOPS_DIR/lib/scheduler/fixtures.sh"

  NOW=1790000000
  SNAPSHOT="$(scheduler__fixture_snapshot "$NOW" t1)"
}

# The open merge request <iid> at <head> on the trunk's base, approved
# <ago> seconds before now.
request() {
  scheduler__fixture_merge_request "$1" "$2" t1 $((NOW - $3))
}

with() {
  SNAPSHOT="$(scheduler__fixture_with "$SNAPSHOT" "$1")"
}

actions() {
  @pluck "$output" '.action' | tr -d ' \n'
}

@test "scheduler__landing__decide: no merge requests, no actions" {
  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "scheduler__landing__decide: a release commit about to land skips the repository and decides nothing else" {
  with "$(request 12 h1 600)"
  SNAPSHOT="$(@set "$SNAPSHOT" '.trunk.release_pending' true)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["skip"]'
  assert_equal "$(@get "$output" '.[0].rule')" release-pending
}

@test "scheduler__landing__decide: one approved merge request on the base is marked as the head, the action carrying its rule and facts" {
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label"]'
  assert_equal "$(@get "$output" '.[0].iid')" 12
  assert_equal "$(@get "$output" '.[0].label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.[0].rule')" head
  assert_equal "$(@get "$output" '.[0].facts.from')" ""
}

@test "scheduler__landing__decide: a forge that already matches the decision yields no actions" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge)"
  with "$(@set "$(request 13 h2 300)" '.label' scheduler/awaiting-merge)"
  with "$(@set "$(request 14 h3 100)" '.approved' false '.label' scheduler/reviewing)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "scheduler__landing__decide: a head whose run is red leaves the queue with the reason, and is labelled reviewing" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","leave"]'
  assert_equal "$(@get "$output" '.[0].label')" scheduler/reviewing
  assert_equal "$(@get "$output" '.[1].reason')" red
  assert_equal "$(@get "$output" '.[1].facts.from')" scheduler/next-merge
}

@test "scheduler__landing__decide: a red run on an older head is not this head's verdict, so it stays the head" {
  with "$(@set "$(request 12 h2 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "scheduler__landing__decide: a stacked merge request is labelled reviewing and never enters the queue, so it leaves nothing" {
  with "$(@set "$(request 12 h1 600)" '.target' feature/base)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label"]'
  assert_equal "$(@get "$output" '.[0].label')" scheduler/reviewing
  assert_equal "$(@get "$output" '.[0].rule')" out
}

@test "scheduler__landing__decide: an approval withdrawn from the marked head reports it leaving" {
  with "$(@set "$(request 12 h1 600)" '.approved' false '.label' scheduler/next-merge)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","leave"]'
  assert_equal "$(@get "$output" '.[1].reason')" approval
}

@test "scheduler__landing__decide: a head that conflicts with the trunk leaves the queue and the next entry becomes the head" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.rebases_cleanly' false)"
  with "$(@set "$(request 13 h2 300)" '.label' scheduler/awaiting-merge)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","label","leave"]'
  assert_equal "$(@get "$output" '.[0].iid')" 13
  assert_equal "$(@get "$output" '.[0].label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.[1].iid')" 12
  assert_equal "$(@get "$output" '.[2].reason')" conflict
}

@test "scheduler__landing__decide: a person's priority beats an older approval, which then awaits" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge)"
  with "$(@set "$(request 13 h2 60)" '.priority' 2)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","label"]'
  assert_equal "$(@get "$output" '.[0].iid')" 13
  assert_equal "$(@get "$output" '.[0].label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.[1].iid')" 12
  assert_equal "$(@get "$output" '.[1].label')" scheduler/awaiting-merge
}

@test "scheduler__landing__decide: at equal priority the older approval is the head and the rest await" {
  with "$(request 13 h2 60)"
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","label"]'
  assert_equal "$(@get "$output" '.[0].iid')" 12
  assert_equal "$(@get "$output" '.[1].iid')" 13
  assert_equal "$(@get "$output" '.[1].label')" scheduler/awaiting-merge
}
