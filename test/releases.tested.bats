#!/usr/bin/env bats
# Covers lib/releases/_tested.sh, check C: a landing passes when the tree it
# left on the trunk is the tree its landing run validated, and is refused,
# with the reason on its merge request, when no merge request landed it,
# when the run on the merged head did not pass, or when the trees differ;
# and the merged head is fetched off the forge's ref when the merge did not
# bring it along. The forge is stubbed; the trees are real.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  import "$SHELLOPS_DIR/lib/releases/_tested.sh"

  ORIGIN="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/origin.git")"
  WORK="$(git__fixture_clone "$ORIGIN" "$BATS_TEST_TMPDIR/work")"
  cd "$WORK" || return 1
  export PROJ="$WORK"
  export GIT_REPO="$WORK"

  NOTES="$BATS_TEST_TMPDIR/notes"
  : > "$NOTES"
  forge__require_token() { echo t; }
  forge__review_ref() { printf '!%s\n' "$1"; }
  forge__create_review_comment() { @get __setup__review_number "$1" '.review_number'; printf '%s %s\n' "$__setup__review_number" "$2" >> "$NOTES"; }
  LANDING=null
  forge__landing_at() { printf '%s\n' "$LANDING"; }
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A merge request's head on a branch: one commit adding <file>, its sha in
# HEAD_SHA, the checkout back on main.
head_on_branch() {
  git_w checkout -q -b topic
  echo "$1" > "$WORK/$1"
  git_w add "$1"
  git_w commit -q -m "feat: $1"
  HEAD_SHA="$(git_w rev-parse HEAD)"
  git_w checkout -q main
}

# The landing the forge answers for the merge of !12 at head <sha>, whose
# run stands in <state>.
landing() {
  @obj __landing__run '.sha' "$1" '.state' "$2"
  @obj __landing__out '.iid' 12 '.head' "$1" '.head_ref' refs/merge-requests/12/head '.run' "$__landing__run"
  println "$__landing__out"
}

@test "releases__tested__assert: a merge whose tree is the tested head's passes, and says so" {
  head_on_branch one
  git_w merge -q --no-ff topic -m "merge !12"
  LANDING="$(landing "$HEAD_SHA" success)"

  run releases__tested__assert HEAD
  assert_success
  assert_output --partial "holds the tree its landing run validated, the merge of !12"
  assert_equal "$(cat "$NOTES")" ""
}

@test "releases__tested__assert: a commit no merge request landed is refused, with no merge request to tell" {
  echo stray > "$WORK/stray"
  git_w add stray
  git_w commit -q -m "pushed by hand"

  run releases__tested__assert HEAD
  assert_failure
  assert_output --partial "no merge request landed $(git_w rev-parse HEAD) on the trunk"
  assert_equal "$(cat "$NOTES")" ""
}

@test "releases__tested__assert: a merged head whose run did not pass is refused, the reason posted on the merge request" {
  head_on_branch one
  git_w merge -q --no-ff topic -m "merge !12"
  LANDING="$(landing "$HEAD_SHA" failure)"

  run releases__tested__assert HEAD
  assert_failure
  assert_output --partial "the run on the merged head $HEAD_SHA did not pass (failure)"
  assert_equal "$(cat "$NOTES")" "12 Check C refused this landing: the run on the merged head $HEAD_SHA did not pass (failure), so the landing was not validated. It earns no dev tag."
}

@test "releases__tested__assert: a merge whose tree is not the tested head's is refused naming both" {
  head_on_branch one
  echo other > "$WORK/other"
  git_w add other
  git_w commit -q -m "landed under it"
  git_w merge -q --no-ff topic -m "merge !12"
  LANDING="$(landing "$HEAD_SHA" success)"

  run releases__tested__assert HEAD
  assert_failure
  assert_output --partial "the tree the trunk holds at $(git_w rev-parse HEAD) is not the tree the landing run validated at $HEAD_SHA"
  assert_equal "$(grep -c '^12 Check C refused' "$NOTES")" 1
}

@test "releases__tested__assert: a merged head the merge did not bring along is fetched off the forge's ref" {
  echo one > "$WORK/one"
  git_w add one
  git_w commit -q -m "squashed !12"
  git clone -q "$ORIGIN" "$BATS_TEST_TMPDIR/other"
  git -C "$BATS_TEST_TMPDIR/other" -c user.email=o@o -c user.name=o -c commit.gpgSign=false checkout -q -b topic
  echo one > "$BATS_TEST_TMPDIR/other/one"
  git -C "$BATS_TEST_TMPDIR/other" add one
  git -C "$BATS_TEST_TMPDIR/other" -c user.email=o@o -c user.name=o -c commit.gpgSign=false commit -q -m "feat: one, on the merge request"
  local head
  head="$(git -C "$BATS_TEST_TMPDIR/other" rev-parse HEAD)"
  git -C "$BATS_TEST_TMPDIR/other" push -q origin "HEAD:refs/merge-requests/12/head"
  LANDING="$(landing "$head" success)"

  run releases__tested__assert HEAD
  assert_success
  assert_equal "$(git_w rev-parse refs/merge-requests/12/head)" "$head"
}

@test "releases__tested__assert: a forge that cannot be asked fails the check without a verdict" {
  forge__landing_at() { return 1; }

  run releases__tested__assert HEAD
  assert_failure
  refute_output --partial "refused"
}
