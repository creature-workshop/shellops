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
  @pluck __actions__pluck_1 "$output" '.action'
  json_of "$__actions__pluck_1"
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
  @get at2 "$output" '.discipline'
  assert_equal "$at2" priority
  @get at3 "$output" '.transitions'
  @len at4 "$at3"
  @enum_values at5 scheduler__landing__EVENT
  @len at6 "$at5"
  assert_equal "$at4" "$at6"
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
  @get at7 "$table" '.transitions'
  @filter at8 "$at7" row_is_not_behind
  @set at9 "$table" '.transitions' "$at8"
  transitions_from "$at9"

  run scheduler__landing__transitions
  assert_failure
  assert_output --partial "the event behind has 0 rows"
}

@test "scheduler__landing__transitions: a row going to a state the queue does not have, or an unknown discipline, fails naming each" {
  table="$(scheduler__landing__transitions)"
  @set at10 "$table" '.discipline' random '.transitions[0].to' scheduler/landed
  transitions_from "$at10"

  run scheduler__landing__transitions
  assert_failure
  assert_output --partial "the discipline is not one the queue kind knows: random"
  assert_output --partial "a state the queue does not have: scheduler/landed"
}

@test "scheduler__landing__decide: no merge requests, no actions" {
  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  @len at11 "$output"
  assert_equal "$at11" 0
}

@test "scheduler__landing__decide: a table not fit to walk fails the tick" {
  with "$(request 12 h1 600)"
  @arr at12
  @obj at13 '.queue' landing '.discipline' priority '.transitions' "$at12"
  transitions_from "$at13"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "the event unrun has 0 rows"
}

@test "scheduler__landing__decide: a row naming an action the tick cannot build fails the tick" {
  with "$(request 12 h1 600)"
  table="$(scheduler__landing__transitions)"
  @arr at14 deploy
  @set at15 "$table" '.transitions[6].actions' "$at14"
  transitions_from "$at15"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "the row for unrun names an action the tick cannot build: deploy"
}

@test "scheduler__landing__decide: one approved merge request on the base is marked, then its run is started, each action carrying the event and facts" {
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run"]'
  @get at16 "$output" '.[0].iid'
  assert_equal "$at16" 12
  @get at17 "$output" '.[0].label'
  assert_equal "$at17" scheduler/next-merge
  @get at18 "$output" '.[0].rule'
  assert_equal "$at18" unrun
  @get at19 "$output" '.[0].facts.from'
  assert_equal "$at19" ""
  @get at20 "$output" '.[1].head'
  assert_equal "$at20" h1
  @get at21 "$output" '.[1].rule'
  assert_equal "$at21" unrun
}

@test "scheduler__landing__decide: a forge that already matches the decision yields no actions" {
  @set at22 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$at22"
  @set at23 "$(request 13 h2 300)" '.label' scheduler/awaiting-merge
  with "$at23"
  @set at24 "$(request 14 h3 100)" '.approved' false '.label' scheduler/reviewing
  with "$at24"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  @len at25 "$output"
  assert_equal "$at25" 0
}

@test "scheduler__landing__decide: a marked head off the trunk's base is rebased onto it, and no run is started" {
  @set SNAPSHOT "$SNAPSHOT" '.trunk.head' t2 '.trunk.base' t2
  @set at26 "$(request 12 h1 600)" '.label' scheduler/next-merge
  with "$at26"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["rebase"]'
  @get at27 "$output" '.[0].rule'
  assert_equal "$at27" off-base
  @get at28 "$output" '.[0].onto'
  assert_equal "$at28" t2
  @get at29 "$output" '.[0].facts.base'
  assert_equal "$at29" t1
}

@test "scheduler__landing__decide: a head whose run on the base is green is merged at its head" {
  @set at30 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 success)"
  with "$at30"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["merge"]'
  @get at31 "$output" '.[0].rule'
  assert_equal "$at31" green
  @get at32 "$output" '.[0].sha'
  assert_equal "$at32" h1
}

@test "scheduler__landing__decide: a head whose run was cancelled gets a run again" {
  @set at33 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 canceled)"
  with "$at33"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["start_run"]'
  @get at34 "$output" '.[0].rule'
  assert_equal "$at34" canceled
}

@test "scheduler__landing__decide: a head whose run has a status the tick does not know fails the tick" {
  @set at35 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 skipped)"
  with "$at35"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_failure
  assert_output --partial "a status the tick does not know: skipped"
}

@test "scheduler__landing__decide: a running run on an older head is cancelled and the head gets a run" {
  @set at36 "$(request 12 h2 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$at36"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["cancel_run","start_run"]'
  @get at37 "$output" '.[0].run'
  assert_equal "$at37" h1
  @get at38 "$output" '.[0].rule'
  assert_equal "$at38" unrun
  @get at39 "$output" '.[0].facts.head'
  assert_equal "$at39" h2
}

@test "scheduler__landing__decide: a running run under a trunk that moved is cancelled and the head is rebased" {
  @set SNAPSHOT "$SNAPSHOT" '.trunk.head' t2 '.trunk.base' t2
  @set at40 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$at40"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["cancel_run","rebase"]'
  @get at41 "$output" '.[0].rule'
  assert_equal "$at41" off-base
  @get at42 "$output" '.[0].facts.trunk_base'
  assert_equal "$at42" t2
}

@test "scheduler__landing__decide: a head whose run is red leaves the queue with the event as its reason, and is labelled reviewing" {
  @set at43 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)"
  with "$at43"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","leave"]'
  @get at44 "$output" '.[0].label'
  assert_equal "$at44" scheduler/reviewing
  @get at45 "$output" '.[0].rule'
  assert_equal "$at45" red
  @get at46 "$output" '.[1].reason'
  assert_equal "$at46" red
  @get at47 "$output" '.[1].facts.from'
  assert_equal "$at47" scheduler/next-merge
}

@test "scheduler__landing__decide: a red run on an older head is not this head's verdict" {
  @set at48 "$(request 12 h2 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 failed)"
  with "$at48"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["start_run"]'
}

@test "scheduler__landing__decide: a stacked merge request is labelled reviewing and never enters the queue, so it leaves nothing" {
  @set at49 "$(request 12 h1 600)" '.target' feature/base
  with "$at49"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label"]'
  @get at50 "$output" '.[0].label'
  assert_equal "$at50" scheduler/reviewing
  @get at51 "$output" '.[0].rule'
  assert_equal "$at51" stacked
}

@test "scheduler__landing__decide: an approval withdrawn from the marked head cancels its run and reports it leaving" {
  @set at52 "$(request 12 h1 600)" '.approved' false '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$at52"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","leave","cancel_run"]'
  @get at53 "$output" '.[1].reason'
  assert_equal "$at53" unapproved
  @get at54 "$output" '.[2].rule'
  assert_equal "$at54" unapproved
}

@test "scheduler__landing__decide: a head that conflicts with the trunk leaves the queue and the next entry becomes the head" {
  @set at55 "$(request 12 h1 600)" '.label' scheduler/next-merge '.rebases_cleanly' false
  with "$at55"
  @set at56 "$(request 13 h2 300)" '.label' scheduler/awaiting-merge
  with "$at56"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run","label","leave"]'
  @get at57 "$output" '.[0].iid'
  assert_equal "$at57" 13
  @get at58 "$output" '.[0].label'
  assert_equal "$at58" scheduler/next-merge
  @get at59 "$output" '.[2].iid'
  assert_equal "$at59" 12
  @get at60 "$output" '.[3].reason'
  assert_equal "$at60" conflicts
}

@test "scheduler__landing__decide: a person's priority beats an older approval, and the demoted head's run is cancelled" {
  @set at61 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$at61"
  @set at62 "$(request 13 h2 60)" '.priority' 2
  with "$at62"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run","label","cancel_run"]'
  @get at63 "$output" '.[0].iid'
  assert_equal "$at63" 13
  @get at64 "$output" '.[2].iid'
  assert_equal "$at64" 12
  @get at65 "$output" '.[2].label'
  assert_equal "$at65" scheduler/awaiting-merge
  @get at66 "$output" '.[3].rule'
  assert_equal "$at66" behind
}

@test "scheduler__landing__decide: at equal priority the older approval is the head and the rest await" {
  with "$(request 13 h2 60)"
  with "$(request 12 h1 600)"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["label","start_run","label"]'
  @get at67 "$output" '.[0].iid'
  assert_equal "$at67" 12
  @get at68 "$output" '.[2].iid'
  assert_equal "$at68" 13
  @get at69 "$output" '.[2].label'
  assert_equal "$at69" scheduler/awaiting-merge
}

@test "scheduler__landing__decide: a running run on a merge request waiting behind the head is cancelled" {
  @set at70 "$(request 12 h1 600)" '.label' scheduler/next-merge '.run' "$(scheduler__fixture_run h1 t1 running)"
  with "$at70"
  @set at71 "$(request 13 h2 60)" '.label' scheduler/awaiting-merge '.run' "$(scheduler__fixture_run h2 t1 running)"
  with "$at71"

  run scheduler__landing__decide "$SNAPSHOT"
  assert_success
  assert_equal "$(json_of "$(actions)")" '["cancel_run"]'
  @get at72 "$output" '.[0].iid'
  assert_equal "$at72" 13
  @get at73 "$output" '.[0].run'
  assert_equal "$at73" h2
}
