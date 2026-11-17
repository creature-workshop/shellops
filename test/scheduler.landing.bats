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
  @pluck __actions__action "$output" '.action'
  json_of "$__actions__action"
}

# Points the tick at a transitions table written from <table>.
transitions_from() {
  @dump __transitions_from__out "$1"
  println "$__transitions_from__out" > "$BATS_TEST_TMPDIR/transitions.yaml"
  __scheduler__landing__TRANSITIONS="$BATS_TEST_TMPDIR/transitions.yaml"
}

@test "scheduler__landing__transitions: the shipped table names the priority discipline and holds one row per event" {
  run scheduler__landing__transitions
  assert_success
  @get discipline "$output" '.discipline'
  assert_equal "$discipline" priority
  @get transitions "$output" '.transitions'
  @len count "$transitions"
  @enum_values values scheduler__landing__EVENT
  @len first "$values"
  assert_equal "$count" "$first"
}

# @filter predicate: true for a row of the table whose event is not behind.
row_is_not_behind() {
  @get __row_is_not_behind__event "$3" .event ''
  if [ "$__row_is_not_behind__event" != behind ]; then
    @true "$1"
  else
    @false "$1"
  fi
}

@test "scheduler__landing__transitions: a table with an event's row missing fails naming the event" {
  table="$(scheduler__landing__transitions)"
  @get transitions "$table" '.transitions'
  @filter first "$transitions" row_is_not_behind
  @set with_transitions "$table" '.transitions' "$first"
  transitions_from "$with_transitions"

  run scheduler__landing__transitions
  assert_failure
  assert_output --partial "the event behind has 0 rows"
}

@test "scheduler__landing__transitions: a row going to a state the queue does not have, or an unknown discipline, fails naming each" {
  table="$(scheduler__landing__transitions)"
  @set options "$table" '.discipline' random '.transitions[0].to' scheduler/landed
  transitions_from "$options"

  run scheduler__landing__transitions
  assert_failure
  assert_output --partial "the discipline is not one the queue kind knows: random"
  assert_output --partial "a state the queue does not have: scheduler/landed"
}

@test "scheduler__landing__decide: no merge requests, no actions" {
  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  @len count "$output"
  assert_equal "$count" 0
}

@test "scheduler__landing__decide: a table not fit to walk fails the tick" {
  with "$(request 12 h1 600)"
  @arr no_transitions
  @obj queue '.queue' landing '.discipline' priority '.transitions' "$no_transitions"
  transitions_from "$queue"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "the event unrun has 0 rows"
}

@test "scheduler__landing__decide: a row naming an action the tick cannot build fails the tick" {
  with "$(request 12 h1 600)"
  table="$(scheduler__landing__transitions)"
  @arr names deploy
  @set options "$table" '.transitions[6].actions' "$names"
  transitions_from "$options"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "the row for unrun names an action the tick cannot build: deploy"
}

@test "scheduler__landing__decide: one approved merge request on the base is marked, then its run is started, each action carrying the event and facts" {
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run"]'
  @get iid "$output" '.[0].iid'
  assert_equal "$iid" 12
  @get label "$output" '.[0].label'
  assert_equal "$label" scheduler/next-merge
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" unrun
  @get from "$output" '.[0].facts.from'
  assert_equal "$from" ""
  @get head "$output" '.[1].head'
  assert_equal "$head" h1
  @get second_rule "$output" '.[1].rule'
  assert_equal "$second_rule" unrun
}

@test "scheduler__landing__decide: a forge that already matches the decision yields no actions" {
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$with_run"
  @set options "$(request 13 h2 300)" '.label' scheduler/awaiting-merge
  with "$options"
  @set options "$(request 14 h3 100)" '.approved' false '.label' scheduler/reviewing
  with "$options"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  @len count "$output"
  assert_equal "$count" 0
}

@test "scheduler__landing__decide: a marked head off the trunk's base is rebased onto it, and no run is started" {
  @set SNAPSHOT "$SNAPSHOT" '.trunk.head' t2 '.trunk.base' t2
  @set options "$(request 12 h1 600)" '.label' scheduler/next-merge
  with "$options"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["rebase"]'
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" off-base
  @get onto "$output" '.[0].onto'
  assert_equal "$onto" t2
  @get base "$output" '.[0].facts.base'
  assert_equal "$base" t1
}

@test "scheduler__landing__decide: a head whose run on the base is green is merged at its head" {
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 success)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["merge"]'
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" green
  @get sha "$output" '.[0].sha'
  assert_equal "$sha" h1
}

@test "scheduler__landing__decide: a head whose run was cancelled gets a run again" {
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 canceled)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["start_run"]'
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" canceled
}

@test "scheduler__landing__decide: a head whose run has a status the tick does not know fails the tick" {
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 skipped)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "a status the tick does not know: skipped"
}

@test "scheduler__landing__decide: a running run on an older head is cancelled and the head gets a run" {
  @set with_run "$(request 12 h2 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["cancel_run","start_run"]'
  @get run "$output" '.[0].run'
  assert_equal "$run" h1
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" unrun
  @get head "$output" '.[0].facts.head'
  assert_equal "$head" h2
}

@test "scheduler__landing__decide: a running run under a trunk that moved is cancelled and the head is rebased" {
  @set SNAPSHOT "$SNAPSHOT" '.trunk.head' t2 '.trunk.base' t2
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["cancel_run","rebase"]'
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" off-base
  @get trunk_base "$output" '.[0].facts.trunk_base'
  assert_equal "$trunk_base" t2
}

@test "scheduler__landing__decide: a head whose run is red leaves the queue with the event as its reason, and is labelled reviewing" {
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","leave"]'
  @get label "$output" '.[0].label'
  assert_equal "$label" scheduler/reviewing
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" red
  @get reason "$output" '.[1].reason'
  assert_equal "$reason" red
  @get from "$output" '.[1].facts.from'
  assert_equal "$from" scheduler/next-merge
}

@test "scheduler__landing__decide: a red run on an older head is not this head's verdict" {
  @set with_run "$(request 12 h2 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["start_run"]'
}

@test "scheduler__landing__decide: a stacked merge request is labelled reviewing and never enters the queue, so it leaves nothing" {
  @set options "$(request 12 h1 600)" '.target' feature/base
  with "$options"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label"]'
  @get label "$output" '.[0].label'
  assert_equal "$label" scheduler/reviewing
  @get rule "$output" '.[0].rule'
  assert_equal "$rule" stacked
}

@test "scheduler__landing__decide: an approval withdrawn from the marked head cancels its run and reports it leaving" {
  @set with_run "$(request 12 h1 600)" '.approved' false '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","leave","cancel_run"]'
  @get reason "$output" '.[1].reason'
  assert_equal "$reason" unapproved
  @get rule "$output" '.[2].rule'
  assert_equal "$rule" unapproved
}

@test "scheduler__landing__decide: a head that conflicts with the trunk leaves the queue and the next entry becomes the head" {
  @set options "$(request 12 h1 600)" '.label' scheduler/next-merge '.rebases_cleanly' false
  with "$options"
  @set options "$(request 13 h2 300)" '.label' scheduler/awaiting-merge
  with "$options"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run","label","leave"]'
  @get iid "$output" '.[0].iid'
  assert_equal "$iid" 13
  @get label "$output" '.[0].label'
  assert_equal "$label" scheduler/next-merge
  @get third_iid "$output" '.[2].iid'
  assert_equal "$third_iid" 12
  @get reason "$output" '.[3].reason'
  assert_equal "$reason" conflicts
}

@test "scheduler__landing__decide: a person's priority beats an older approval, and the demoted head's run is cancelled" {
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$with_run"
  @set options "$(request 13 h2 60)" '.priority' 2
  with "$options"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run","label","cancel_run"]'
  @get iid "$output" '.[0].iid'
  assert_equal "$iid" 13
  @get third_iid "$output" '.[2].iid'
  assert_equal "$third_iid" 12
  @get label "$output" '.[2].label'
  assert_equal "$label" scheduler/awaiting-merge
  @get rule "$output" '.[3].rule'
  assert_equal "$rule" behind
}

@test "scheduler__landing__decide: at equal priority the older approval is the head and the rest await" {
  with "$(request 13 h2 60)"
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run","label"]'
  @get iid "$output" '.[0].iid'
  assert_equal "$iid" 12
  @get third_iid "$output" '.[2].iid'
  assert_equal "$third_iid" 13
  @get label "$output" '.[2].label'
  assert_equal "$label" scheduler/awaiting-merge
}

@test "scheduler__landing__decide: a running run on a merge request waiting behind the head is cancelled" {
  @set with_run "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$with_run"
  @set with_run "$(request 13 h2 60)" '.label' scheduler/awaiting-merge '.run' "$(scheduler__fixture_run h2 t1 running)"
  with "$with_run"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["cancel_run"]'
  @get iid "$output" '.[0].iid'
  assert_equal "$iid" 13
  @get run "$output" '.[0].run'
  assert_equal "$run" h2
}
