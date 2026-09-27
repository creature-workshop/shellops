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
  OPTIONS="$(@set "$(scheduler__landing__options gl-xxx)" \
    '.branch' main \
    '.lease' "$(@obj '.ref' refs/scheduler/lease/landing '.sha' "$LEASE")"
  )"

  # The forge as the stubs answer for it: one open merge request at HEAD of
  # the branch feat, marked and approved, with a running landing run.
  REVIEW="$(@obj '.iid' 12 '.sha' h1 '.head' feat '.base' main '.labels' "$(@arr "$(@obj '.name' scheduler/next-merge)")")"
  RUN="$(@obj '.id' 7012 '.sha' h1 '.status' running)"
  APPROVAL="$(@obj '.approved' true '.approved_at' 1789990000)"

  gitlab_get_review() { printf '%s\n' "$REVIEW"; }
  gitlab_landing_run() { printf '%s\n' "$RUN"; }
  gitlab_review_approval() { printf '%s\n' "$APPROVAL"; }
  gitlab_reconcile_review_labels() { wrote "labels $(@get "$1" '.review_number') add=$(@join "$2" ,) remove=$(@join "$3" ,)"; }
  gitlab_cancel_run() { wrote "cancel $2"; }
  gitlab_start_landing_run() { wrote "start $(@get "$1" '.review_number')"; }
  gitlab_merge_review() { wrote "merge $(@get "$1" '.review_number') at $2"; }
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
  @pluck "$1" '.outcome' | tr -d ' \n'
}

# The actions the decide emits, each as it builds them.
label_action() {
  @obj '.action' label '.iid' 12 '.rule' unrun '.facts' "$(@obj)" '.label' scheduler/next-merge
}

cancel_action() {
  @obj '.action' cancel_run '.iid' 12 '.rule' behind '.facts' "$(@obj)" '.run' "${1:-h1}"
}

rebase_action() {
  @obj '.action' rebase '.iid' 12 '.rule' off-base '.facts' "$(@obj '.head' "$1" '.base' t0)" '.onto' "$2"
}

start_action() {
  @obj '.action' start_run '.iid' 12 '.rule' unrun '.facts' "$(@obj)" '.head' "${1:-h1}"
}

merge_action() {
  @obj '.action' merge '.iid' 12 '.rule' green '.facts' "$(@obj)" '.sha' "${1:-h1}"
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
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(label_action)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_equal "$(writes)" "labels 12 add=scheduler/next-merge remove=scheduler/reviewing,scheduler/awaiting-merge"
}

@test "scheduler__landing__act: a merge request leaving the queue is reported and nothing is written" {
  local leaving
  leaving="$(@obj '.action' leave '.iid' 12 '.rule' red '.facts' "$(@obj)" '.reason' red)"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$leaving")"
  assert_success
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_regex "$stderr" "!12 leaves the queue: red"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: a release about to land leaves the repository alone" {
  local skipping
  skipping="$(@obj '.action' skip '.iid' null '.rule' release-pending '.facts' "$(@obj)")"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$skipping")"
  assert_success
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: a landing run still running on the commit the tick decided about is cancelled by its id" {
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(cancel_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_equal "$(writes)" "cancel 7012"
}

@test "scheduler__landing__act: a landing run that has finished since the tick read it is left alone" {
  RUN="$(@set "$RUN" '.status' success)"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(cancel_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["skipped"]'
  assert_equal "$(@get "$output" '.[0].reason')" "its landing run has finished"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: a landing run that is another commit now is left alone" {
  RUN="$(@set "$RUN" '.sha' h2)"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(cancel_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["skipped"]'
  assert_equal "$(@get "$output" '.[0].reason')" "its landing run is another commit now"
}

@test "scheduler__landing__act: the head is replayed onto the trunk and pushed with the tick's lease" {
  local head onto
  head="$(push_feat)"
  onto="$(move_trunk)"
  REVIEW="$(@set "$REVIEW" '.sha' "$head")"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(rebase_action "$head" "$onto")")"
  assert_success
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_equal "$(git -C "$FORGE" rev-parse "refs/heads/feat^")" "$onto"
  assert_equal "$(git -C "$FORGE" show refs/heads/feat:feat)" feat
}

@test "scheduler__landing__act: a head that moved since the tick read it is not rebased" {
  local head onto
  head="$(push_feat)"
  onto="$(move_trunk)"
  REVIEW="$(@set "$REVIEW" '.sha' moved-on)"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(rebase_action "$head" "$onto")")"
  assert_success
  assert_equal "$(outcomes "$output")" '["skipped"]'
  assert_equal "$(@get "$output" '.[0].reason')" "its head moved"
  assert_equal "$(git -C "$FORGE" rev-parse refs/heads/feat)" "$head"
}

@test "scheduler__landing__act: a lease another tick took refuses the rebase, and the branch stays where it was" {
  local head onto
  head="$(push_feat)"
  onto="$(move_trunk)"
  REVIEW="$(@set "$REVIEW" '.sha' "$head")"
  git_c push -q --force origin "$onto:refs/scheduler/lease/landing"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(rebase_action "$head" "$onto")")"
  assert_failure
  assert_regex "$stderr" "the remote refused the push"
  assert_equal "$(git -C "$FORGE" rev-parse refs/heads/feat)" "$head"
}

@test "scheduler__landing__act: the landing run is started on the marked head" {
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(start_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_equal "$(writes)" "start 12"
}

@test "scheduler__landing__act: a merge request the tick labelled and finds unmarked fails the tick, naming the label" {
  REVIEW="$(@set "$REVIEW" '.labels' "$(@arr "$(@obj '.name' type/fix)")")"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(start_action h1)")"
  assert_failure
  assert_regex "$stderr" "!12 does not carry scheduler/next-merge after it was set"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: under --dry-run an unmarked merge request still says the run it would have started" {
  REVIEW="$(@set "$REVIEW" '.labels' "$(@arr "$(@obj '.name' type/fix)")")"

  run --separate-stderr scheduler__landing__act "$(@set "$OPTIONS" '.dry_run' true)" "$(@arr "$(start_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["dry-run"]'
  assert_regex "$stderr" "would start the landing run of !12"
}

@test "scheduler__landing__act: the merge carries the head that was tested" {
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(merge_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_equal "$(writes)" "merge 12 at h1"
}

@test "scheduler__landing__act: an approval withdrawn between the tick's reading and the merge stops it" {
  APPROVAL="$(@set "$APPROVAL" '.approved' false)"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(merge_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["skipped"]'
  assert_equal "$(@get "$output" '.[0].reason')" "its approval was withdrawn"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: a head that moved between the tick's reading and the merge stops it" {
  REVIEW="$(@set "$REVIEW" '.sha' h2)"

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(merge_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["skipped"]'
  assert_equal "$(@get "$output" '.[0].reason')" "its head moved"
  assert_equal "$(writes)" ""
}

@test "scheduler__landing__act: under --dry-run every action is resolved and nothing is written" {
  local head onto dry
  head="$(push_feat)"
  onto="$(move_trunk)"
  REVIEW="$(@set "$REVIEW" '.sha' "$head")"
  dry="$(@set "$OPTIONS" '.dry_run' true)"

  run --separate-stderr scheduler__landing__act "$dry" "$(@arr \
    "$(label_action)" \
    "$(cancel_action h1)" \
    "$(rebase_action "$head" "$onto")" \
    "$(start_action "$head")" \
    "$(merge_action "$head")"
  )"
  assert_success
  assert_equal "$(outcomes "$output")" '["dry-run","dry-run","dry-run","dry-run","dry-run"]'
  assert_regex "$stderr" "would label !12 scheduler/next-merge"
  assert_regex "$stderr" "would cancel the landing run of !12 on h1"
  assert_regex "$stderr" "would rebase !12 onto $onto"
  assert_regex "$stderr" "would merge !12 at $head"
  assert_equal "$(writes)" ""
  assert_equal "$(git -C "$FORGE" rev-parse refs/heads/feat)" "$head"
}

@test "scheduler__landing__act: --dry-run still skips an action whose fact has moved" {
  REVIEW="$(@set "$REVIEW" '.sha' h2)"

  run --separate-stderr scheduler__landing__act "$(@set "$OPTIONS" '.dry_run' true)" "$(@arr "$(merge_action h1)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["skipped"]'
}

@test "scheduler__landing__act: a write the forge refuses ends the tick, and what was performed is still reported" {
  gitlab_cancel_run() { return 1; }

  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(label_action)" "$(cancel_action h1)" "$(merge_action h1)")"
  assert_failure
  assert_equal "$(outcomes "$output")" '["performed"]'
  assert_equal "$(writes)" "labels 12 add=scheduler/next-merge remove=scheduler/reviewing,scheduler/awaiting-merge"
}

@test "scheduler__landing__act: a tick that writes holds its queue's lease, and one that does not is refused" {
  run --separate-stderr scheduler__landing__act "$(@set "$OPTIONS" '.lease' "$(@obj)")" "$(@arr "$(label_action)")"
  assert_failure
  assert_regex "$stderr" "a tick writes under its queue's lease"
  assert_equal "$(writes)" ""

  run --separate-stderr scheduler__landing__act "$(@set "$OPTIONS" '.lease' "$(@obj)" '.dry_run' true)" "$(@arr "$(label_action)")"
  assert_success
  assert_equal "$(outcomes "$output")" '["dry-run"]'
}

@test "scheduler__landing__act: an action the adaptor cannot perform fails the tick, naming it" {
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr "$(@obj '.action' deploy '.iid' 12)")"
  assert_failure
  assert_regex "$stderr" "an action the adaptor cannot perform: deploy"
}

@test "scheduler__landing__act: no actions is nothing done and nothing written" {
  run --separate-stderr scheduler__landing__act "$OPTIONS" "$(@arr)"
  assert_success
  assert_equal "$(@len "$output")" 0
  assert_equal "$(writes)" ""
}
