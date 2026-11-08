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
  gitlab_review_approval() { @get __setup__get_1 "$1" '.review_number'; @obj __setup__obj_2 '.approved' true '.approved_at' 1789990000; @get __gitlab_review_approval__out "$APPROVALS" ".\"$__setup__get_1\"" "$__setup__obj_2"; println "$__gitlab_review_approval__out"; }
  gitlab_landing_run() { @get __setup__get_3 "$1" '.review_number'; @get __gitlab_landing_run__out "$RUNS" ".\"$__setup__get_3\"" null; println "$__gitlab_landing_run__out"; }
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
  @arr __reviewed__arr_4
  @obj __reviewed__out '.iid' "$1" '.head' "$2" '.target' main '.labels' "${3:-$__reviewed__arr_4}"
  println "$__reviewed__out"
}

waiting() {
  @push REVIEWS "$REVIEWS" "$1"
}

running_on() {
  @obj __running_on__obj_5 '.id' 7012 '.sha' "$2" '.status' running
  @set RUNS "$RUNS" ".\"$1\"" "$__running_on__obj_5"
}

@test "scheduler__landing__read: a forge with no open merge request is the trunk and an empty queue" {
  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get at6 "$output" '.trunk.branch'
  assert_equal "$at6" main
  @get at7 "$output" '.trunk.head'
  assert_equal "$at7" "$(git -C "$FORGE" rev-parse main)"
  @get at8 "$output" '.trunk.base'
  assert_equal "$at8" "$(git -C "$FORGE" rev-parse main)"
  @get at9 "$output" '.merge_requests'
  @len at10 "$at9"
  assert_equal "$at10" 0
  @get at11 "$output" '.now'
  assert_equal "$at11" "$NOW"
}

@test "scheduler__landing__read: the trunk it lands on is the branch the forge calls its default when the options name none" {
  gitlab_default_branch() { printf 'main\n'; }

  run scheduler__landing__read "$(scheduler__landing__options gl-xxx)"
  assert_success
  @get at12 "$output" '.trunk.branch'
  assert_equal "$at12" main
}

@test "scheduler__landing__read: a head is read with the commit it forked from, and that it rebases onto the trunk" {
  local head
  head="$(push_branch feat origin/main)"
  move_trunk second > /dev/null
  waiting "$(reviewed 12 "$head")"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get at13 "$output" '.merge_requests[0].iid'
  assert_equal "$at13" 12
  @get at14 "$output" '.merge_requests[0].head'
  assert_equal "$at14" "$head"
  @get at15 "$output" '.merge_requests[0].target'
  assert_equal "$at15" main
  @get at16 "$output" '.merge_requests[0].base'
  assert_equal "$at16" "$(git -C "$FORGE" rev-parse main~1)"
  @get at17 "$output" '.merge_requests[0].rebases_cleanly'
  assert_equal "$at17" true
  @get at18 "$output" '.merge_requests[0].approved'
  assert_equal "$at18" true
  @get at19 "$output" '.merge_requests[0].approved_at'
  assert_equal "$at19" 1789990000
  @get at20 "$output" '.merge_requests[0].run'
  assert_equal "$at20" null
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
  @get at21 "$output" '.merge_requests[0].rebases_cleanly'
  assert_equal "$at21" false
}

@test "scheduler__landing__trunk: the branch, its tip, and the tip as the commit a head rebases onto" {
  git_c fetch -q origin

  run scheduler__landing__trunk "$OPTIONS" main
  assert_success
  @get at22 "$output" '.branch'
  assert_equal "$at22" main
  @get at23 "$output" '.head'
  assert_equal "$at23" "$(git -C "$FORGE" rev-parse main)"
  @get at24 "$output" '.base'
  assert_equal "$at24" "$(git -C "$FORGE" rev-parse main)"
}

@test "scheduler__landing__trunk: a branch the clone does not hold fails" {
  run scheduler__landing__trunk "$OPTIONS" never-fetched
  assert_failure
}

@test "scheduler__landing__marks: the state the labels show and the priority a person set" {
  @arr at25 type/fix scheduler/next-merge priority/urgent
  run scheduler__landing__marks "$at25"
  assert_success
  @get at26 "$output" '.label'
  assert_equal "$at26" scheduler/next-merge
  @get at27 "$output" '.priority'
  assert_equal "$at27" 2
}

@test "scheduler__landing__marks: low scores below no priority at all, and the highest of several wins" {
  @arr at28 priority/low
  @get at29 "$(scheduler__landing__marks "$at28")" '.priority'
  assert_equal "$at29" -1
  @arr at30 priority/low priority/high
  @get at31 "$(scheduler__landing__marks "$at30")" '.priority'
  assert_equal "$at31" 1
}

@test "scheduler__landing__marks: labels carrying no mark show no state and no priority" {
  @arr at32 type/fix
  run scheduler__landing__marks "$at32"
  assert_success
  @get at33 "$output" '.label'
  assert_equal "$at33" ""
  @get at34 "$output" '.priority'
  assert_equal "$at34" 0
}

@test "scheduler__landing__read: the marks a merge request carries are its state and its priority" {
  local head
  head="$(push_branch feat origin/main)"
  @arr at35 type/fix scheduler/next-merge priority/urgent
  waiting "$(reviewed 12 "$head" "$at35")"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get at36 "$output" '.merge_requests[0].label'
  assert_equal "$at36" scheduler/next-merge
  @get at37 "$output" '.merge_requests[0].priority'
  assert_equal "$at37" 2
}

@test "scheduler__landing__read: a landing run is read with the commit it was rebased on" {
  local head
  head="$(push_branch feat origin/main)"
  move_trunk second > /dev/null
  waiting "$(reviewed 12 "$head")"
  running_on 12 "$head"

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get at38 "$output" '.merge_requests[0].run.sha'
  assert_equal "$at38" "$head"
  @get at39 "$output" '.merge_requests[0].run.base'
  assert_equal "$at39" "$(git -C "$FORGE" rev-parse main~1)"
  @get at40 "$output" '.merge_requests[0].run.status'
  assert_equal "$at40" running
}

@test "scheduler__landing__read: a run on a commit the clone no longer holds is on no base at all" {
  local head
  head="$(push_branch feat origin/main)"
  waiting "$(reviewed 12 "$head")"
  running_on 12 0000000000000000000000000000000000000000

  run scheduler__landing__read "$OPTIONS"
  assert_success
  @get at41 "$output" '.merge_requests[0].run.base'
  assert_equal "$at41" ""
  @get at42 "$output" '.merge_requests[0].run.status'
  assert_equal "$at42" running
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
  @pluck at43 "$output" '.action'
  assert_equal "$(json_of "$at43")" '["label","start_run"]'
  @get at44 "$output" '.[0].label'
  assert_equal "$at44" scheduler/next-merge
  @get at45 "$output" '.[1].head'
  assert_equal "$at45" "$head"
}
