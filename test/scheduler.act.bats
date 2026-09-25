#!/usr/bin/env bats
# Covers a tick performing what it decided (lib/scheduler/_act.sh, reached
# through lib/scheduler/api.sh): the queue's state rendered as labels, a merge
# request leaving reported, the lease a writing tick must hold, and a --dry-run
# that writes nothing. The forge's writes are stubbed on the adaptor; the lease
# sits on a real bare repository standing in for the forge.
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
