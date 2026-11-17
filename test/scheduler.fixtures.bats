#!/usr/bin/env bats
# Covers the snapshot fixtures (lib/scheduler/fixtures.sh): the forge a case
# of the tick logic starts from, with the shape lib/scheduler/api.sh says a
# snapshot carries, and a merge request added to it.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/scheduler/api.sh"
  import "$SHELLOPS_DIR/lib/scheduler/fixtures.sh"
}

@test "scheduler__fixture_snapshot: a forge at now whose trunk stands at a commit that is also the base, no merge requests" {
  run scheduler__fixture_snapshot 1790000000 t1
  assert_success
  @get now "$output" '.now'
  assert_equal "$now" 1790000000
  @get branch "$output" '.trunk.branch'
  assert_equal "$branch" main
  @get head "$output" '.trunk.head'
  assert_equal "$head" t1
  @get base "$output" '.trunk.base'
  assert_equal "$base" t1
  @get merge_requests "$output" '.merge_requests'
  @len count "$merge_requests"
  assert_equal "$count" 0
}

@test "scheduler__fixture_merge_request: approved on its head, targeting main, with no priority, label or run, rebasing cleanly" {
  run scheduler__fixture_merge_request 12 h1 t1 1789990000
  assert_success
  @get iid "$output" '.iid'
  assert_equal "$iid" 12
  @get head "$output" '.head'
  assert_equal "$head" h1
  @get target "$output" '.target'
  assert_equal "$target" main
  @get base "$output" '.base'
  assert_equal "$base" t1
  @get approved "$output" '.approved'
  assert_equal "$approved" true
  @get approved_at "$output" '.approved_at'
  assert_equal "$approved_at" 1789990000
  @get priority "$output" '.priority'
  assert_equal "$priority" 0
  @get label "$output" '.label'
  assert_equal "$label" ""
  @get run "$output" '.run'
  assert_equal "$run" null
  @get rebases_cleanly "$output" '.rebases_cleanly'
  assert_equal "$rebases_cleanly" true
}

@test "scheduler__fixture_run: a landing run of a commit on a base in a status" {
  run scheduler__fixture_run h1 t1 running
  assert_success
  @get sha "$output" '.sha'
  assert_equal "$sha" h1
  @get base "$output" '.base'
  assert_equal "$base" t1
  @get output_status "$output" '.status'
  assert_equal "$output_status" running
}

@test "scheduler__fixture_with: adds a merge request to the snapshot's open ones, in order" {
  snapshot="$(scheduler__fixture_snapshot 1790000000 t1)"
  snapshot="$(scheduler__fixture_with "$snapshot" "$(scheduler__fixture_merge_request 12 h1 t1 1789990000)")"

  run scheduler__fixture_with "$snapshot" "$(scheduler__fixture_merge_request 13 h2 t1 1789995000)"
  assert_success
  @get merge_requests "$output" '.merge_requests'
  @pluck iid "$merge_requests" '.iid'
  assert_equal "$(json_of "$iid")" '[12,13]'
}
