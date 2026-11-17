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
  @set OPTIONS "$(scheduler__landing__options gl-xxx)" '.branch' main

  # The clock the snapshot is stamped with, held still so the case can name it.
  NOW=1790000000
  time__epoch_seconds() { printf '%s\n' "$NOW"; }

  # The forge's answers: the open merge requests, and per merge request its
  # approval and its landing run, each keyed by iid.
  @arr REVIEWS
  @obj APPROVALS
  @obj RUNS
  gitlab_open_reviews() { printf '%s\n' "$REVIEWS"; }
  gitlab_review_approval() { @get __setup__review_number "$1" '.review_number'; @obj __setup__approval '.approved' true '.approved_at' 1789990000; @get __gitlab_review_approval__out "$APPROVALS" ".\"$__setup__review_number\"" "$__setup__approval"; println "$__gitlab_review_approval__out"; }
  gitlab_landing_run() { @get __setup__review_number "$1" '.review_number'; @get __gitlab_landing_run__out "$RUNS" ".\"$__setup__review_number\"" null; println "$__gitlab_landing_run__out"; }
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

# One open merge request as the forge lists it; the stubs above answer its
# approval, given a while ago, and its landing run, none unless running_on
# gives it one.
reviewed() {
  @arr __reviewed__empty
  @obj __reviewed__out '.iid' "$1" '.head' "$2" '.target' main '.labels' "${3:-$__reviewed__empty}"
  println "$__reviewed__out"
}

waiting() {
  @push REVIEWS "$REVIEWS" "$1"
}

running_on() {
  @obj __running_on__id '.id' 7012 '.sha' "$2" '.status' running
  @set RUNS "$RUNS" ".\"$1\"" "$__running_on__id"
}

@test "scheduler__landing__read: a forge with no open merge request is the trunk and an empty queue" {
  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get branch "$output" '.trunk.branch'
  assert_equal "$branch" main
  @get head "$output" '.trunk.head'
  assert_equal "$head" "$(git -C "$FORGE" rev-parse main)"
  @get base "$output" '.trunk.base'
  assert_equal "$base" "$(git -C "$FORGE" rev-parse main)"
  @get merge_requests "$output" '.merge_requests'
  @len count "$merge_requests"
  assert_equal "$count" 0
  @get now "$output" '.now'
  assert_equal "$now" "$NOW"
}

@test "scheduler__landing__read: the trunk it lands on is the branch the forge calls its default when the options name none" {
  gitlab_default_branch() { printf 'main\n'; }

  run scheduler__landing__read "$(scheduler__landing__options gl-xxx)"
  assert_success
  @get branch "$output" '.trunk.branch'
  assert_equal "$branch" main
}

@test "scheduler__landing__read: a head is read with the commit it forked from, and that it rebases onto the trunk" {
  local head
  head="$(push_branch feat origin/main)"
  move_trunk second > /dev/null
  waiting "$(reviewed 12 "$head")"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get iid "$output" '.merge_requests[0].iid'
  assert_equal "$iid" 12
  @get merge_requests_head "$output" '.merge_requests[0].head'
  assert_equal "$merge_requests_head" "$head"
  @get target "$output" '.merge_requests[0].target'
  assert_equal "$target" main
  @get base "$output" '.merge_requests[0].base'
  assert_equal "$base" "$(git -C "$FORGE" rev-parse main~1)"
  @get rebases_cleanly "$output" '.merge_requests[0].rebases_cleanly'
  assert_equal "$rebases_cleanly" true
  @get approved "$output" '.merge_requests[0].approved'
  assert_equal "$approved" true
  @get approved_at "$output" '.merge_requests[0].approved_at'
  assert_equal "$approved_at" 1789990000
  @get run "$output" '.merge_requests[0].run'
  assert_equal "$run" null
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
  @get rebases_cleanly "$output" '.merge_requests[0].rebases_cleanly'
  assert_equal "$rebases_cleanly" false
}

@test "scheduler__landing__trunk: the branch, its tip, and the tip as the commit a head rebases onto" {
  git_c fetch -q origin

  run scheduler__landing__trunk "$OPTIONS" main
  assert_success
  @get branch "$output" '.branch'
  assert_equal "$branch" main
  @get head "$output" '.head'
  assert_equal "$head" "$(git -C "$FORGE" rev-parse main)"
  @get base "$output" '.base'
  assert_equal "$base" "$(git -C "$FORGE" rev-parse main)"
}

@test "scheduler__landing__trunk: a branch the clone does not hold fails" {
  run scheduler__landing__trunk "$OPTIONS" never-fetched
  assert_failure
}

@test "scheduler__landing__marks: the state the labels show and the priority a person set" {
  @arr paths type/fix scheduler/next-merge priority/urgent
  run scheduler__landing__marks "$paths"
  assert_success
  @get label "$output" '.label'
  assert_equal "$label" scheduler/next-merge
  @get priority "$output" '.priority'
  assert_equal "$priority" 2
}

@test "scheduler__landing__marks: low scores below no priority at all, and the highest of several wins" {
  @arr labels priority/low
  @get priority "$(scheduler__landing__marks "$labels")" '.priority'
  assert_equal "$priority" -1
  @arr paths priority/low priority/high
  @get value "$(scheduler__landing__marks "$paths")" '.priority'
  assert_equal "$value" 1
}

@test "scheduler__landing__marks: labels carrying no mark show no state and no priority" {
  @arr paths type/fix
  run scheduler__landing__marks "$paths"
  assert_success
  @get label "$output" '.label'
  assert_equal "$label" ""
  @get priority "$output" '.priority'
  assert_equal "$priority" 0
}

@test "scheduler__landing__read: the marks a merge request carries are its state and its priority" {
  local head
  head="$(push_branch feat origin/main)"
  @arr paths type/fix scheduler/next-merge priority/urgent
  waiting "$(reviewed 12 "$head" "$paths")"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get label "$output" '.merge_requests[0].label'
  assert_equal "$label" scheduler/next-merge
  @get priority "$output" '.merge_requests[0].priority'
  assert_equal "$priority" 2
}

@test "scheduler__landing__read: a landing run is read with the commit it was rebased on" {
  local head
  head="$(push_branch feat origin/main)"
  move_trunk second > /dev/null
  waiting "$(reviewed 12 "$head")"
  running_on 12 "$head"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get sha "$output" '.merge_requests[0].run.sha'
  assert_equal "$sha" "$head"
  @get base "$output" '.merge_requests[0].run.base'
  assert_equal "$base" "$(git -C "$FORGE" rev-parse main~1)"
  @get run_status "$output" '.merge_requests[0].run.status'
  assert_equal "$run_status" running
}

@test "scheduler__landing__read: a run on a commit the clone no longer holds is on no base at all" {
  local head
  head="$(push_branch feat origin/main)"
  waiting "$(reviewed 12 "$head")"
  running_on 12 0000000000000000000000000000000000000000

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get base "$output" '.merge_requests[0].run.base'
  assert_equal "$base" ""
  @get run_status "$output" '.merge_requests[0].run.status'
  assert_equal "$run_status" running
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
  @pluck action "$output" '.action'
  assert_equal "$(json_of "$action")" '["label","start_run"]'
  @get label "$output" '.[0].label'
  assert_equal "$label" scheduler/next-merge
  @get second_head "$output" '.[1].head'
  assert_equal "$second_head" "$head"
}
