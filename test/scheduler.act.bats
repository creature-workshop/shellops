#!/usr/bin/env bats
# Covers a tick performing what it decided (lib/scheduler/_act.sh, reached
# through lib/scheduler/api.sh): each action's check read again before its
# write, the writes themselves, the ones skipped because the fact they rested
# on had moved, and a --dry-run that resolves every check and writes nothing.
# The forge's answers and writes are stubbed on the adaptor; the rebase runs
# in a real clone of a bare repository standing in for the forge.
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
  WROTE="$BATS_TEST_TMPDIR/wrote"
  : > "$WROTE"

  LEASE="$(git_c commit-tree --no-gpg-sign "$(git_c hash-object -w -t tree /dev/null)" -m lease)"
  git_c push -q origin "$LEASE:refs/scheduler/lease/landing"
  @obj __setup__obj_1 '.ref' refs/scheduler/lease/landing '.sha' "$LEASE"
  @set OPTIONS "$(scheduler__landing__options gl-xxx)" \
    '.branch' main \
    '.lease' "$__setup__obj_1"

  # The forge as the stubs answer for it: one open merge request at HEAD of
  # the branch feat, marked and approved, with a running landing run.
  @obj __setup__obj_2 '.name' scheduler/next-merge
  @arr __setup__arr_3 "$__setup__obj_2"
  @obj REVIEW '.iid' 12 '.sha' h1 '.head' feat '.base' main '.labels' "$__setup__arr_3"
  @obj RUN '.id' 7012 '.sha' h1 '.status' running
  @obj APPROVAL '.approved' true '.approved_at' 1789990000

  gitlab_get_review() { printf '%s\n' "$REVIEW"; }
  gitlab_landing_run() { printf '%s\n' "$RUN"; }
  gitlab_review_approval() { printf '%s\n' "$APPROVAL"; }
  gitlab_reconcile_review_labels() { @get __setup__get_4 "$1" '.review_number'; @join __setup__join_5 "$2" ,; @join __setup__join_6 "$3" ,; wrote "labels $__setup__get_4 add=$__setup__join_5 remove=$__setup__join_6"; }
  gitlab_cancel_run() { wrote "cancel $2"; }
  gitlab_start_landing_run() { @get __setup__get_7 "$1" '.review_number'; wrote "start $__setup__get_7"; }
  gitlab_merge_review() { @get __setup__get_8 "$1" '.review_number'; wrote "merge $__setup__get_8 at $2"; }
}

git_c() {
  git -C "$CLONE" -c user.email=t@t -c user.name=t -c commit.gpgSign=false "$@"
}

wrote() {
  printf '%s\n' "$1" >> "$WROTE"
}

writes() {
  cat "$WROTE"
}

outcomes() {
  @pluck __outcomes__pluck_9 "$1" '.outcome'
  json_of "$__outcomes__pluck_9"
}

# The actions the decide emits, each as it builds them.
label_action() {
  @obj __label_action__obj_10
  @obj __label_action__out '.action' label '.iid' 12 '.rule' unrun '.facts' "$__label_action__obj_10" '.label' scheduler/next-merge
  println "$__label_action__out"
}

cancel_action() {
  @obj __cancel_action__obj_11
  @obj __cancel_action__out '.action' cancel_run '.iid' 12 '.rule' behind '.facts' "$__cancel_action__obj_11" '.run' "${1:-h1}"
  println "$__cancel_action__out"
}

rebase_action() {
  @obj __rebase_action__obj_12 '.head' "$1" '.base' t0
  @obj __rebase_action__out '.action' rebase '.iid' 12 '.rule' off-base '.facts' "$__rebase_action__obj_12" '.onto' "$2"
  println "$__rebase_action__out"
}

start_action() {
  @obj __start_action__obj_13
  @obj __start_action__out '.action' start_run '.iid' 12 '.rule' unrun '.facts' "$__start_action__obj_13" '.head' "${1:-h1}"
  println "$__start_action__out"
}

merge_action() {
  @obj __merge_action__obj_14
  @obj __merge_action__out '.action' merge '.iid' 12 '.rule' green '.facts' "$__merge_action__obj_14" '.sha' "${1:-h1}"
  println "$__merge_action__out"
}

# Pushes the branch feat to the forge with one commit of its own, and prints
# the commit it left there.
push_feat() {
  git_c checkout -q -B feat origin/main
  echo feat > "$CLONE/feat"
  git_c add feat
  git_c commit -q -m "feat: a file of its own"
  git_c push -q origin feat
  git_c checkout -q --detach
  git_c rev-parse feat
}

# Moves the forge's trunk on by one commit and prints it.
move_trunk() {
  git_c checkout -q -B main origin/main
  echo more > "$CLONE/trunk"
  git_c add trunk
  git_c commit -q -m "trunk: more"
  git_c push -q origin main
  git_c checkout -q --detach
  git_c rev-parse main
}

@test "scheduler__landing__act: the state goes on the merge request and the other two come off" {
  @arr at15 "$(label_action)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at15"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["performed"]'
  assert_equal "$(writes)" "labels 12 add=scheduler/next-merge remove=scheduler/reviewing,scheduler/awaiting-merge"
}

@test "scheduler__landing__act: a merge request leaving the queue is reported and nothing is written" {
  local leaving
  @obj at16
  @obj leaving '.action' leave '.iid' 12 '.rule' red '.facts' "$at16" '.reason' red

  @arr at17 "$leaving"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at17"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["performed"]'
  assert_regex "$stderr" "!12 leaves the queue: red"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: a landing run still running on the commit the tick decided about is cancelled by its id" {
  @arr at18 "$(cancel_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at18"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["performed"]'
  assert_equal "$(writes)" "cancel 7012"
}

@test "scheduler__landing__act: a landing run that has finished since the tick read it is left alone" {
  @set RUN "$RUN" '.status' success

  @arr at19 "$(cancel_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at19"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["skipped"]'
  @get at20 "$output" '.[0].reason'
  assert_equal "$at20" "its landing run has finished"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: a landing run that is another commit now is left alone" {
  @set RUN "$RUN" '.sha' h2

  @arr at21 "$(cancel_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at21"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["skipped"]'
  @get at22 "$output" '.[0].reason'
  assert_equal "$at22" "its landing run is another commit now"
}

@test "scheduler__landing__act: the head is replayed onto the trunk and pushed with the tick's lease" {
  local head onto
  head="$(push_feat)"
  onto="$(move_trunk)"
  @set REVIEW "$REVIEW" '.sha' "$head"

  @arr at23 "$(rebase_action "$head" "$onto")"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at23"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["performed"]'
  assert_equal "$(git -C "$FORGE" rev-parse "refs/heads/feat^")" "$onto"
  assert_equal "$(git -C "$FORGE" show refs/heads/feat:feat)" feat
}

@test "scheduler__landing__act: a head that moved since the tick read it is not rebased" {
  local head onto
  head="$(push_feat)"
  onto="$(move_trunk)"
  @set REVIEW "$REVIEW" '.sha' moved-on

  @arr at24 "$(rebase_action "$head" "$onto")"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at24"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["skipped"]'
  @get at25 "$output" '.[0].reason'
  assert_equal "$at25" "its head moved"
  assert_equal "$(git -C "$FORGE" rev-parse refs/heads/feat)" "$head"
}

@test "scheduler__landing__act: a lease another tick took refuses the rebase, and the branch stays where it was" {
  local head onto
  head="$(push_feat)"
  onto="$(move_trunk)"
  @set REVIEW "$REVIEW" '.sha' "$head"
  git_c push -q --force origin "$onto:refs/scheduler/lease/landing"

  @arr at26 "$(rebase_action "$head" "$onto")"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at26"
  assert_failure
  assert_regex "$stderr" "the remote refused the push"
  assert_equal "$(git -C "$FORGE" rev-parse refs/heads/feat)" "$head"
}

@test "scheduler__landing__act: the landing run is started on the marked head" {
  @arr at27 "$(start_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at27"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["performed"]'
  assert_equal "$(writes)" "start 12"
}

@test "scheduler__landing__act: a merge request the tick labelled and finds unmarked fails the tick, naming the label" {
  @obj at28 '.name' type/fix
  @arr at29 "$at28"
  @set REVIEW "$REVIEW" '.labels' "$at29"

  @arr at30 "$(start_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at30"
  assert_failure
  assert_regex "$stderr" "!12 does not carry scheduler/next-merge after it was set"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: under --dry-run an unmarked merge request still says the run it would have started" {
  @obj at31 '.name' type/fix
  @arr at32 "$at31"
  @set REVIEW "$REVIEW" '.labels' "$at32"

  @set at33 "$OPTIONS" '.dry_run' true
  @arr at34 "$(start_action h1)"
  run --separate-stderr scheduler__landing__act "$at33" "$at34"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["dry-run"]'
  assert_regex "$stderr" "would start the landing run of !12"
}

@test "scheduler__landing__act: the merge carries the head that was tested" {
  @arr at35 "$(merge_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at35"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["performed"]'
  assert_equal "$(writes)" "merge 12 at h1"
}

@test "scheduler__landing__act: an approval withdrawn between the tick's reading and the merge stops it" {
  @set APPROVAL "$APPROVAL" '.approved' false

  @arr at36 "$(merge_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at36"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["skipped"]'
  @get at37 "$output" '.[0].reason'
  assert_equal "$at37" "its approval was withdrawn"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: a head that moved between the tick's reading and the merge stops it" {
  @set REVIEW "$REVIEW" '.sha' h2

  @arr at38 "$(merge_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at38"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["skipped"]'
  @get at39 "$output" '.[0].reason'
  assert_equal "$at39" "its head moved"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: under --dry-run every action is resolved and nothing is written" {
  local head onto dry
  head="$(push_feat)"
  onto="$(move_trunk)"
  @set REVIEW "$REVIEW" '.sha' "$head"
  @set dry "$OPTIONS" '.dry_run' true

  @arr at40 \
    "$(label_action)" \
    "$(cancel_action h1)" \
    "$(rebase_action "$head" "$onto")" \
    "$(start_action "$head")" \
    "$(merge_action "$head")"
  run --separate-stderr scheduler__landing__act "$dry" "$at40"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["dry-run","dry-run","dry-run","dry-run","dry-run"]'
  assert_regex "$stderr" "would label !12 scheduler/next-merge"
  assert_regex "$stderr" "would cancel the landing run of !12 on h1"
  assert_regex "$stderr" "would rebase !12 onto $onto"
  assert_regex "$stderr" "would merge !12 at $head"
  assert_equal "$(writes)" ""
  assert_equal "$(git -C "$FORGE" rev-parse refs/heads/feat)" "$head"
}

@test "scheduler__landing__act: --dry-run still skips an action whose fact has moved" {
  @set REVIEW "$REVIEW" '.sha' h2

  @set at41 "$OPTIONS" '.dry_run' true
  @arr at42 "$(merge_action h1)"
  run --separate-stderr scheduler__landing__act "$at41" "$at42"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["skipped"]'
}

@test "scheduler__landing__act: a write the forge refuses ends the tick, and what was performed is still reported" {
  gitlab_cancel_run() { return 1; }

  @arr at43 "$(label_action)" "$(cancel_action h1)" "$(merge_action h1)"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at43"
  assert_failure
  assert_equal "$(json_of "$(outcomes "$output")")" '["performed"]'
  assert_equal "$(writes)" "labels 12 add=scheduler/next-merge remove=scheduler/reviewing,scheduler/awaiting-merge"
}

@test "scheduler__landing__act: a tick that writes holds its queue's lease, and one that does not is refused" {
  @obj at44
  @set at45 "$OPTIONS" '.lease' "$at44"
  @arr at46 "$(label_action)"
  run --separate-stderr scheduler__landing__act "$at45" "$at46"
  assert_failure
  assert_regex "$stderr" "a tick writes under its queue's lease"
  assert_equal "$(writes)" ""

  @obj at47
  @set at48 "$OPTIONS" '.lease' "$at47" '.dry_run' true
  @arr at49 "$(label_action)"
  run --separate-stderr scheduler__landing__act "$at48" "$at49"
  assert_success
  assert_equal "$(json_of "$(outcomes "$output")")" '["dry-run"]'
}

@test "scheduler__landing__act: an action the adaptor cannot perform fails the tick, naming it" {
  @obj at50 '.action' deploy '.iid' 12
  @arr at51 "$at50"
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at51"
  assert_failure
  assert_regex "$stderr" "an action the adaptor cannot perform: deploy"
}

@test "scheduler__landing__act: no actions is nothing done and nothing written" {
  @arr at52
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$at52"
  assert_success
  @len at53 "$output"
  assert_equal "$at53" 0
  assert_equal "$(writes)" ""
}
