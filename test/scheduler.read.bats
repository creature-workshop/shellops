#!/usr/bin/env bats
# Covers one tick's reading of a repository (lib/scheduler/_read.sh, reached
# through lib/scheduler/api.sh): the trunk and the release about to land on
# it, the marks a merge request carries, and the snapshot that composes them
# with what the clone says of each head: the commit it is rebased on, whether
# it rebases at all, and the base of its landing run. The forge's answers are
# stubbed on the adaptor, one per question; the clone is a real one, cloned
# from a bare repository standing in for the forge.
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

# Pushes <branch> to the forge with one commit adding a file of its own, from
# the commit <from>, and prints the commit it left there.
push_branch() {
  git_c checkout -q -B "$1" "$2"
  echo "$1" > "$CLONE/$1"
  git_c add "$1"
  git_c commit -q -m "$1: a file of its own"
  git_c push -q origin "$1"
  git_c checkout -q --detach
  git_c rev-parse "$1"
}

# Moves the forge's trunk on by one commit and prints it.
move_trunk() {
  git_c checkout -q -B main origin/main
  echo "$1" > "$CLONE/trunk-$1"
  git_c add "trunk-$1"
  git_c commit -q -m "trunk: $1"
  git_c push -q origin main
  git_c checkout -q --detach
  git_c rev-parse main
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

# One open merge request as the forge lists it; the stubs above answer its
# approval, given a while ago, and its landing run, none unless running_on
# gives it one.
reviewed() {
  @obj '.iid' "$1" '.head' "$2" '.target' main '.labels' "${3:-$(@arr)}"
}

waiting() {
  REVIEWS="$(@push "$REVIEWS" "$1")"
}

running_on() {
  RUNS="$(@set "$RUNS" ".\"$1\"" "$(@obj '.id' 7012 '.sha' "$2" '.status' running)")"
}

@test "scheduler__landing__read: a forge with no open merge request is the trunk and an empty queue" {
  run scheduler__landing__read "$OPTIONS"
  assert_success
  assert_equal "$(@get "$output" '.trunk.branch')" main
  assert_equal "$(@get "$output" '.trunk.head')" "$(git -C "$FORGE" rev-parse main)"
  assert_equal "$(@get "$output" '.trunk.base')" "$(git -C "$FORGE" rev-parse main)"
  assert_equal "$(@get "$output" '.trunk.release_pending')" false
  assert_equal "$(@len "$(@get "$output" '.merge_requests')")" 0
  assert_equal "$(@get "$output" '.now')" "$NOW"
}

@test "scheduler__landing__read: the trunk it lands on is the branch the forge calls its default when the options name none" {
  gitlab_default_branch() { printf 'main\n'; }

  run scheduler__landing__read "$(scheduler__landing__options gl-xxx)"
  assert_success
  assert_equal "$(@get "$output" '.trunk.branch')" main
}

@test "scheduler__landing__read: a head is read with the commit it forked from, and that it rebases onto the trunk" {
  local head
  head="$(push_branch feat origin/main)"
  move_trunk second > /dev/null
  waiting "$(reviewed 12 "$head")"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  assert_equal "$(@get "$output" '.merge_requests[0].iid')" 12
  assert_equal "$(@get "$output" '.merge_requests[0].head')" "$head"
  assert_equal "$(@get "$output" '.merge_requests[0].target')" main
  assert_equal "$(@get "$output" '.merge_requests[0].base')" "$(git -C "$FORGE" rev-parse main~1)"
  assert_equal "$(@get "$output" '.merge_requests[0].rebases_cleanly')" true
  assert_equal "$(@get "$output" '.merge_requests[0].approved')" true
  assert_equal "$(@get "$output" '.merge_requests[0].approved_at')" 1789990000
  assert_equal "$(@get "$output" '.merge_requests[0].run')" null
}

@test "scheduler__landing__read: a head whose commits clash with the trunk does not rebase cleanly" {
  local head
  git_c checkout -q -B feat origin/main
  echo mine > "$CLONE/shared"
  git_c add shared
  git_c commit -q -m "feat: the shared file"
  git_c push -q origin feat
  head="$(git_c rev-parse feat)"
  git_c checkout -q -B main origin/main
  echo theirs > "$CLONE/shared"
  git_c add shared
  git_c commit -q -m "trunk: the shared file"
  git_c push -q origin main
  git_c checkout -q --detach
  waiting "$(reviewed 12 "$head")"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  assert_equal "$(@get "$output" '.merge_requests[0].rebases_cleanly')" false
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

@test "scheduler__landing__read: the marks a merge request carries are its state and its priority" {
  local head
  head="$(push_branch feat origin/main)"
  waiting "$(reviewed 12 "$head" "$(@arr type/fix scheduler/next-merge priority/urgent)")"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  assert_equal "$(@get "$output" '.merge_requests[0].label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.merge_requests[0].priority')" 2
}

@test "scheduler__landing__read: a landing run is read with the commit it was rebased on" {
  local head
  head="$(push_branch feat origin/main)"
  move_trunk second > /dev/null
  waiting "$(reviewed 12 "$head")"
  running_on 12 "$head"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  assert_equal "$(@get "$output" '.merge_requests[0].run.sha')" "$head"
  assert_equal "$(@get "$output" '.merge_requests[0].run.base')" "$(git -C "$FORGE" rev-parse main~1)"
  assert_equal "$(@get "$output" '.merge_requests[0].run.status')" running
}

@test "scheduler__landing__read: a run on a commit the clone no longer holds is on no base at all" {
  local head
  head="$(push_branch feat origin/main)"
  waiting "$(reviewed 12 "$head")"
  running_on 12 0000000000000000000000000000000000000000

  run scheduler__landing__read "$OPTIONS"
  assert_success
  assert_equal "$(@get "$output" '.merge_requests[0].run.base')" ""
  assert_equal "$(@get "$output" '.merge_requests[0].run.status')" running
}

@test "scheduler__landing__read: a head the clone cannot reach fails the read, naming the merge request" {
  waiting "$(reviewed 12 0000000000000000000000000000000000000000)"

  run scheduler__landing__read "$OPTIONS"
  assert_failure
  assert_output --partial "!12 could not be read: the clone does not hold its head"
}

@test "scheduler__landing__read: a forge that refuses the queue fails the read" {
  gitlab_open_reviews() { return 1; }

  run scheduler__landing__read "$OPTIONS"
  assert_failure
}

@test "scheduler__landing__read: a forge that will not answer one merge request's approval fails the read, naming it" {
  local head
  head="$(push_branch feat origin/main)"
  waiting "$(reviewed 12 "$head")"
  gitlab_review_approval() { return 1; }

  run scheduler__landing__read "$OPTIONS"
  assert_failure
  assert_output --partial "!12 could not be read: the forge would not answer its approval"
}

@test "scheduler__landing__read: a forge that will not answer one merge request's landing run fails the read, naming it" {
  local head
  head="$(push_branch feat origin/main)"
  waiting "$(reviewed 12 "$head")"
  gitlab_landing_run() { return 1; }

  run scheduler__landing__read "$OPTIONS"
  assert_failure
  assert_output --partial "!12 could not be read: the forge would not answer its landing run"
}

@test "scheduler__landing__read: the snapshot it takes is the one the tick decides on" {
  local head
  head="$(push_branch feat origin/main)"
  waiting "$(reviewed 12 "$head")"

  run scheduler__landing__decide "$(scheduler__landing__read "$OPTIONS")"
  assert_success
  assert_equal "$(@pluck "$output" '.action' | tr -d ' \n')" '["label","start_run"]'
  assert_equal "$(@get "$output" '.[0].label')" scheduler/next-merge
  assert_equal "$(@get "$output" '.[1].head')" "$head"
}
