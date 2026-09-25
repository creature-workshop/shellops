#!/usr/bin/env bats
# Covers the snapshot fixtures (lib/scheduler/fixtures.sh): the forge a case
# of the tick logic starts from, with the shape lib/scheduler/api.sh says a
# snapshot carries, and a merge request added to it.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/scheduler/api.sh"
  import "$SHELLOPS_DIR/lib/scheduler/fixtures.sh"
}

@test "scheduler__fixture_snapshot: a forge at now whose trunk stands at a commit that is also the base, no release pending, no merge requests" {
  run scheduler__fixture_snapshot 1790000000 t1
  assert_success
  assert_equal "$(@get "$output" '.now')" 1790000000
  assert_equal "$(@get "$output" '.trunk.branch')" main
  assert_equal "$(@get "$output" '.trunk.head')" t1
  assert_equal "$(@get "$output" '.trunk.base')" t1
  assert_equal "$(@get "$output" '.trunk.release_pending')" false
  assert_equal "$(@len "$(@get "$output" '.merge_requests')")" 0
}

@test "scheduler__fixture_merge_request: approved on its head, targeting main, with no priority, label or run, rebasing cleanly" {
  run scheduler__fixture_merge_request 12 h1 t1 1789990000
  assert_success
  assert_equal "$(@get "$output" '.iid')" 12
  assert_equal "$(@get "$output" '.head')" h1
  assert_equal "$(@get "$output" '.target')" main
  assert_equal "$(@get "$output" '.base')" t1
  assert_equal "$(@get "$output" '.approved')" true
  assert_equal "$(@get "$output" '.approved_at')" 1789990000
  assert_equal "$(@get "$output" '.priority')" 0
  assert_equal "$(@get "$output" '.label')" ""
  assert_equal "$(@get "$output" '.run')" null
  assert_equal "$(@get "$output" '.rebases_cleanly')" true
}

@test "scheduler__fixture_run: a landing run of a commit on a base in a status" {
  run scheduler__fixture_run h1 t1 running
  assert_success
  assert_equal "$(@get "$output" '.sha')" h1
  assert_equal "$(@get "$output" '.base')" t1
  assert_equal "$(@get "$output" '.status')" running
}

@test "scheduler__fixture_with: adds a merge request to the snapshot's open ones, in order" {
  snapshot="$(scheduler__fixture_snapshot 1790000000 t1)"
  snapshot="$(scheduler__fixture_with "$snapshot" "$(scheduler__fixture_merge_request 12 h1 t1 1789990000)")"

  run scheduler__fixture_with "$snapshot" "$(scheduler__fixture_merge_request 13 h2 t1 1789995000)"
  assert_success
  assert_equal "$(@pluck "$(@get "$output" '.merge_requests')" '.iid' | tr -d ' \n')" '[12,13]'
}
