#!/usr/bin/env bats
# Covers two questions one tick's reading of a repository asks
# (lib/scheduler/_read.sh, reached through lib/scheduler/api.sh): the trunk
# and the release about to land on it, and the marks a merge request carries.
# The forge's answers are stubbed on the adaptor, one per question; the clone
# is a real one, cloned from a bare repository standing in for the forge.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/scheduler/api.sh"
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"

  export SHELLOPS_FORGE=gitlab
  forge__load_adaptor gitlab

  FORGE="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/forge.git")"
  CLONE="$(git__fixture_clone "$FORGE" "$BATS_TEST_TMPDIR/tick")"
  export PROJ="$CLONE"
  OPTIONS="$(@set "$(scheduler__landing__options gl-xxx)" '.branch' main)"

  # The clock the snapshot is stamped with, held still so the case can name it.
  NOW=1790000000
  time__epoch_seconds() { printf '%s\n' "$NOW"; }

  # The forge's answers: the open merge requests, and per merge request its
  # approval and its landing run, each keyed by iid.
  REVIEWS="$(@arr)"
  APPROVALS="$(@obj)"
  RUNS="$(@obj)"
  gitlab_open_reviews() { printf '%s\n' "$REVIEWS"; }
  gitlab_review_approval() { @get "$APPROVALS" ".\"$(@get "$1" '.review_number')\"" "$(@obj '.approved' true '.approved_at' 1789990000)"; }
  gitlab_landing_run() { @get "$RUNS" ".\"$(@get "$1" '.review_number')\"" null; }
  gitlab_default_branch() { printf 'main\n'; }
  gitlab_run_status() { printf '%s\n' '{"carried":true,"state":"success","url":""}'; }
}

git_c() {
  git -C "$CLONE" -c user.email=t@t -c user.name=t -c commit.gpgSign=false "$@"
}

# Puts a release record at the trunk's tip, as the release job leaves one.
record_the_trunk() {
  git_c checkout -q -B main origin/main
  git_c commit -q --allow-empty -m "chore: release 1.2.3

$(releases__record__trailer 1.2.3)"
  git_c push -q origin main
  git_c checkout -q --detach
  git_c rev-parse main
}

@test "scheduler__landing__trunk: the branch, its tip, the commit a head rebases onto, and no release pending" {
  git_c fetch -q origin

  run scheduler__landing__trunk "$OPTIONS" main
  assert_success
  assert_equal "$(@get "$output" '.branch')" main
  assert_equal "$(@get "$output" '.head')" "$(git -C "$FORGE" rev-parse main)"
  assert_equal "$(@get "$output" '.base')" "$(git -C "$FORGE" rev-parse main)"
  assert_equal "$(@get "$output" '.release_pending')" false
}

@test "scheduler__landing__trunk: the base is the commit under a record at the tip" {
  record_the_trunk > /dev/null
  git_c fetch -q origin

  run scheduler__landing__trunk "$OPTIONS" main
  assert_success
  assert_equal "$(@get "$output" '.head')" "$(git -C "$FORGE" rev-parse main)"
  assert_equal "$(@get "$output" '.base')" "$(git -C "$FORGE" rev-parse main~1)"
  assert_equal "$(@get "$output" '.release_pending')" false
}

@test "scheduler__landing__trunk: a branch the clone does not hold fails" {
  run scheduler__landing__trunk "$OPTIONS" never-fetched
  assert_failure
}

@test "scheduler__landing__trunk: a run still going on a trunk carrying no record yet is a release about to land" {
  gitlab_run_status() { printf '%s\n' '{"carried":true,"state":"pending","url":""}'; }

  run scheduler__landing__trunk "$OPTIONS" main
  assert_success
  assert_equal "$(@get "$output" '.release_pending')" true
}

@test "scheduler__landing__trunk: a run still going once the record is at the tip is no longer a release about to land" {
  gitlab_run_status() { printf '%s\n' '{"carried":true,"state":"pending","url":""}'; }
  record_the_trunk > /dev/null
  git_c fetch -q origin

  run scheduler__landing__trunk "$OPTIONS" main
  assert_success
  assert_equal "$(@get "$output" '.release_pending')" false
}

@test "scheduler__landing__marks: the state the labels show and the priority a person set" {
  run scheduler__landing__marks "$(@arr type/fix scheduler/next-merge priority/urgent)"
  assert_success
  assert_equal "$(@get "$output" '.label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.priority')" 2
}

@test "scheduler__landing__marks: low scores below no priority at all, and the highest of several wins" {
  assert_equal "$(@get "$(scheduler__landing__marks "$(@arr priority/low)")" '.priority')" -1
  assert_equal "$(@get "$(scheduler__landing__marks "$(@arr priority/low priority/high)")" '.priority')" 1
}

@test "scheduler__landing__marks: labels carrying no mark show no state and no priority" {
  run scheduler__landing__marks "$(@arr type/fix)"
  assert_success
  assert_equal "$(@get "$output" '.label')" ""
  assert_equal "$(@get "$output" '.priority')" 0
}
