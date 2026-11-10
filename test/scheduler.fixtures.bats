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
  @get at1 "$output" '.now'
  assert_equal "$at1" 1790000000
  @get at2 "$output" '.trunk.branch'
  assert_equal "$at2" main
  @get at3 "$output" '.trunk.head'
  assert_equal "$at3" t1
  @get at4 "$output" '.trunk.base'
  assert_equal "$at4" t1
  @get at5 "$output" '.merge_requests'
  @len at6 "$at5"
  assert_equal "$at6" 0
}

@test "scheduler__fixture_merge_request: approved on its head, targeting main, with no priority, label or run, rebasing cleanly" {
  run scheduler__fixture_merge_request 12 h1 t1 1789990000
  assert_success
  @get at7 "$output" '.iid'
  assert_equal "$at7" 12
  @get at8 "$output" '.head'
  assert_equal "$at8" h1
  @get at9 "$output" '.target'
  assert_equal "$at9" main
  @get at10 "$output" '.base'
  assert_equal "$at10" t1
  @get at11 "$output" '.approved'
  assert_equal "$at11" true
  @get at12 "$output" '.approved_at'
  assert_equal "$at12" 1789990000
  @get at13 "$output" '.priority'
  assert_equal "$at13" 0
  @get at14 "$output" '.label'
  assert_equal "$at14" ""
  @get at15 "$output" '.run'
  assert_equal "$at15" null
  @get at16 "$output" '.rebases_cleanly'
  assert_equal "$at16" true
}

@test "scheduler__fixture_run: a landing run of a commit on a base in a status" {
  run scheduler__fixture_run h1 t1 running
  assert_success
  @get at17 "$output" '.sha'
  assert_equal "$at17" h1
  @get at18 "$output" '.base'
  assert_equal "$at18" t1
  @get at19 "$output" '.status'
  assert_equal "$at19" running
}

@test "scheduler__fixture_with: adds a merge request to the snapshot's open ones, in order" {
  snapshot="$(scheduler__fixture_snapshot 1790000000 t1)"
  snapshot="$(scheduler__fixture_with "$snapshot" "$(scheduler__fixture_merge_request 12 h1 t1 1789990000)")"

  run scheduler__fixture_with "$snapshot" "$(scheduler__fixture_merge_request 13 h2 t1 1789995000)"
  assert_success
  @get at20 "$output" '.merge_requests'
  @pluck at21 "$at20" '.iid'
  assert_equal "$(json_of "$at21")" '[12,13]'
}
