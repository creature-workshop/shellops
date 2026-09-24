#!/usr/bin/env bats
# Covers the landing queue's tick logic (lib/scheduler/_landing.sh, reached
# through lib/scheduler/api.sh): from one snapshot of the forge and the
# queue's transitions, which merge requests are in the queue, which is the
# head, and the actions one tick takes, each with the event that fired and
# the facts it read; and the transitions table checked before it is walked.
# Every case is a fixture snapshot (lib/scheduler/fixtures.sh), and the
# unchanged-forge case yields nothing.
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

# Points the tick at a transitions table written from <table>.
transitions_from() {
  printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/transitions.yaml"
  __scheduler__landing__TRANSITIONS="$BATS_TEST_TMPDIR/transitions.yaml"
}

@test "scheduler__landing__transitions: the shipped table names the priority discipline and holds one row per event" {
  run scheduler__landing__transitions
  assert_success
  assert_equal "$(@get "$output" '.discipline')" priority
  assert_equal "$(@len "$(@get "$output" '.transitions')")" "$(@len "$(@enum_values scheduler__landing__EVENT)")"
}

@test "scheduler__landing__transitions: a table with an event's row missing fails naming the event" {
  table="$(scheduler__landing__transitions)"
  transitions_from "$(@set "$table" '.transitions' "$(@filter "$(@get "$table" '.transitions')" '.event != "behind"')")"

  run scheduler__landing__transitions
  assert_failure
  assert_output --partial "the event behind has 0 rows"
}

@test "scheduler__landing__transitions: a row going to a state the queue does not have, or an unknown discipline, fails naming each" {
  table="$(scheduler__landing__transitions)"
  transitions_from "$(@set "$table" '.discipline' random '.transitions[0].to' scheduler/landed)"

  run scheduler__landing__transitions
  assert_failure
  assert_output --partial "the discipline is not one the queue kind knows: random"
  assert_output --partial "a state the queue does not have: scheduler/landed"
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

@test "scheduler__landing__decide: a table not fit to walk fails the tick" {
  with "$(request 12 h1 600)"
  transitions_from "$(@obj '.queue' landing '.discipline' priority '.transitions' "$(@arr)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "the event unrun has 0 rows"
}

@test "scheduler__landing__decide: a row naming an action the tick cannot build fails the tick" {
  with "$(request 12 h1 600)"
  table="$(scheduler__landing__transitions)"
  transitions_from "$(@set "$table" '.transitions[6].actions' "$(@arr deploy)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "the row for unrun names an action the tick cannot build: deploy"
}

@test "scheduler__landing__decide: one approved merge request on the base is marked, then its run is started, each action carrying the event and facts" {
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","start_run"]'
  assert_equal "$(@get "$output" '.[0].iid')" 12
  assert_equal "$(@get "$output" '.[0].label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.[0].rule')" unrun
  assert_equal "$(@get "$output" '.[0].facts.from')" ""
  assert_equal "$(@get "$output" '.[1].head')" h1
  assert_equal "$(@get "$output" '.[1].rule')" unrun
}

@test "scheduler__landing__decide: a forge that already matches the decision yields no actions" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)")"
  with "$(@set "$(request 13 h2 300)" '.label' scheduler/awaiting-merge)"
  with "$(@set "$(request 14 h3 100)" '.approved' false '.label' scheduler/reviewing)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "scheduler__landing__decide: a marked head off the trunk's base is rebased onto it, and no run is started" {
  SNAPSHOT="$(@set "$SNAPSHOT" '.trunk.head' t2 '.trunk.base' t2)"
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["rebase"]'
  assert_equal "$(@get "$output" '.[0].rule')" off-base
  assert_equal "$(@get "$output" '.[0].onto')" t2
  assert_equal "$(@get "$output" '.[0].facts.base')" t1
}

@test "scheduler__landing__decide: a head whose run on the base is green is merged at its head" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 success)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["merge"]'
  assert_equal "$(@get "$output" '.[0].rule')" green
  assert_equal "$(@get "$output" '.[0].sha')" h1
}

@test "scheduler__landing__decide: a head whose run was cancelled gets a run again" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 canceled)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["start_run"]'
  assert_equal "$(@get "$output" '.[0].rule')" canceled
}

@test "scheduler__landing__decide: a head whose run has a status the tick does not know fails the tick" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 skipped)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "a status the tick does not know: skipped"
}

@test "scheduler__landing__decide: a running run on an older head is cancelled and the head gets a run" {
  with "$(@set "$(request 12 h2 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["cancel_run","start_run"]'
  assert_equal "$(@get "$output" '.[0].run')" h1
  assert_equal "$(@get "$output" '.[0].rule')" unrun
  assert_equal "$(@get "$output" '.[0].facts.head')" h2
}

@test "scheduler__landing__decide: a running run under a trunk that moved is cancelled and the head is rebased" {
  SNAPSHOT="$(@set "$SNAPSHOT" '.trunk.head' t2 '.trunk.base' t2)"
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["cancel_run","rebase"]'
  assert_equal "$(@get "$output" '.[0].rule')" off-base
  assert_equal "$(@get "$output" '.[0].facts.trunk_base')" t2
}

@test "scheduler__landing__decide: a head whose run is red leaves the queue with the event as its reason, and is labelled reviewing" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","leave"]'
  assert_equal "$(@get "$output" '.[0].label')" scheduler/reviewing
  assert_equal "$(@get "$output" '.[0].rule')" red
  assert_equal "$(@get "$output" '.[1].reason')" red
  assert_equal "$(@get "$output" '.[1].facts.from')" scheduler/next-merge
}

@test "scheduler__landing__decide: a red run on an older head is not this head's verdict" {
  with "$(@set "$(request 12 h2 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["start_run"]'
}

@test "scheduler__landing__decide: a stacked merge request is labelled reviewing and never enters the queue, so it leaves nothing" {
  with "$(@set "$(request 12 h1 600)" '.target' feature/base)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label"]'
  assert_equal "$(@get "$output" '.[0].label')" scheduler/reviewing
  assert_equal "$(@get "$output" '.[0].rule')" stacked
}

@test "scheduler__landing__decide: an approval withdrawn from the marked head cancels its run and reports it leaving" {
  with "$(@set "$(request 12 h1 600)" '.approved' false '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","leave","cancel_run"]'
  assert_equal "$(@get "$output" '.[1].reason')" unapproved
  assert_equal "$(@get "$output" '.[2].rule')" unapproved
}

@test "scheduler__landing__decide: a head that conflicts with the trunk leaves the queue and the next entry becomes the head" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.rebases_cleanly' false)"
  with "$(@set "$(request 13 h2 300)" '.label' scheduler/awaiting-merge)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","start_run","label","leave"]'
  assert_equal "$(@get "$output" '.[0].iid')" 13
  assert_equal "$(@get "$output" '.[0].label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.[2].iid')" 12
  assert_equal "$(@get "$output" '.[3].reason')" conflicts
}

@test "scheduler__landing__decide: a person's priority beats an older approval, and the demoted head's run is cancelled" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)")"
  with "$(@set "$(request 13 h2 60)" '.priority' 2)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","start_run","label","cancel_run"]'
  assert_equal "$(@get "$output" '.[0].iid')" 13
  assert_equal "$(@get "$output" '.[2].iid')" 12
  assert_equal "$(@get "$output" '.[2].label')" scheduler/awaiting-merge
  assert_equal "$(@get "$output" '.[3].rule')" behind
}

@test "scheduler__landing__decide: at equal priority the older approval is the head and the rest await" {
  with "$(request 13 h2 60)"
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["label","start_run","label"]'
  assert_equal "$(@get "$output" '.[0].iid')" 12
  assert_equal "$(@get "$output" '.[2].iid')" 13
  assert_equal "$(@get "$output" '.[2].label')" scheduler/awaiting-merge
}

@test "scheduler__landing__decide: a running run on a merge request waiting behind the head is cancelled" {
  with "$(@set "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)")"
  with "$(@set "$(request 13 h2 60)" '.label' scheduler/awaiting-merge '.run' "$(scheduler__fixture_run h2 t1 running)")"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(actions)" '["cancel_run"]'
  assert_equal "$(@get "$output" '.[0].iid')" 13
  assert_equal "$(@get "$output" '.[0].run')" h2
}
