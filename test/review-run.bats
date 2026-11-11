#!/usr/bin/env bats
# Covers `.scripts/review-run`: the branch the head is pushed to and the
# repository it is pushed through, the options the wait is made with, and
# the exit status each outcome gives. git__repository__force and
# forge__wait_for_run are stubbed to record what they are handed.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/.scripts/review-run"

  # The repository identity the defaults come from.
  function manifest__get() {
    case "$1" in
      org) echo ksoft ;;
      repo) echo docs ;;
    esac
  }
  export -f manifest__get

  export SHELLOPS_FORGE=gitlab
  export FORGE_ADMIN_TOKEN=admin
  export FORGEJO_TOKEN=fj
  export CI_MERGE_REQUEST_IID=136
  unset OTHER_TOKEN

  OUTCOME='{"state":"success","url":"https://forgejo/runs/468"}'
  PUSHES="$BATS_TEST_TMPDIR/pushes"
  WAITS="$BATS_TEST_TMPDIR/waits"
  : > "$PUSHES"
  : > "$WAITS"

  function git__repository__force() {
    printf '%s %s %s\n' "$(@to_json __logged "$1"; println "$__logged")" "$2" "$3" >> "$PUSHES"
  }
  export -f git__repository__force

  function forge__wait_for_run() {
    { @to_json __logged "$1"; println "$__logged"; } >> "$WAITS"
    printf '%s\n' "$OUTCOME"
  }
  export -f forge__wait_for_run
}

@test "review-run: pushes the head to review/<review> through the forge's copy, as the user with the forge's token" {
  run --separate-stderr main --forge forgejo --sha abc --user bot
  assert_success
  assert_output "$OUTCOME"
  run cat "$PUSHES"
  assert_line '{"kind":"worktree","forge":"forgejo","remote":"review-forgejo","host":"https://staging.creature-workshop.com","owner":"ksoft","repo":"docs","user":"bot","token_env":"FORGEJO_TOKEN"} review/136 abc'
}

@test "review-run: waits on the same copy with the forge's token" {
  run --separate-stderr main --forge forgejo --sha abc --user bot
  assert_success
  run cat "$WAITS"
  assert_line '{"forge":"forgejo","host":"","owner":"ksoft","repo":"docs","sha":"abc","timeout_seconds":1800,"interval_seconds":15,"grace_seconds":120,"token":"fj"}'
}

@test "review-run: --review names the branch's review, and --branch the branch itself" {
  run --separate-stderr main --forge forgejo --sha abc --user bot --review 7
  assert_success
  run cat "$PUSHES"
  assert_line --partial ' review/7 abc'

  run --separate-stderr main --forge forgejo --sha abc --user bot --branch probe/abc
  assert_success
  run cat "$PUSHES"
  assert_line --partial ' probe/abc abc'
}

@test "review-run: refuses a run that is not from a review when no branch is named" {
  unset CI_MERGE_REQUEST_IID
  run --separate-stderr main --forge forgejo --sha abc --user bot
  assert_failure
  assert_equal "$stderr" "ERROR: This run isn't from a review. Name one with --review, or the branch with --branch."
  run cat "$PUSHES"
  assert_output ""
}

@test "review-run: --host, --owner, --repo and --token-env reach the push and the wait" {
  export OTHER_TOKEN=other
  run --separate-stderr main --forge forgejo --sha abc --user bot --host https://fj.example --owner o --repo r --token-env OTHER_TOKEN --timeout 60
  assert_success
  run cat "$PUSHES"
  assert_line --partial '"host":"https://fj.example","owner":"o","repo":"r","user":"bot","token_env":"OTHER_TOKEN"}'
  run cat "$WAITS"
  assert_line --partial '"host":"https://fj.example","owner":"o","repo":"r","sha":"abc","timeout_seconds":60'
  assert_line --partial '"token":"other"'
}

@test "review-run: a run that failed is printed and exits non-zero" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  run main --forge forgejo --sha abc --user bot
  assert_failure
  assert_line "$OUTCOME"
  assert_line --partial 'forgejo answered failure for abc: https://forgejo/runs/469'
}

@test "review-run: a forge that ran nothing exits non-zero" {
  OUTCOME='{"state":"none","url":""}'
  run main --forge forgejo --sha abc --user bot
  assert_failure
  assert_line "$OUTCOME"
  assert_line --partial 'forgejo answered none for abc'
}

@test "review-run: --forge, --sha and --user are required" {
  run main --sha abc --user bot
  assert_failure
  assert_line --partial '--forge is required'

  run main --forge forgejo --user bot
  assert_failure
  assert_line --partial '--sha is required'

  run main --forge forgejo --sha abc
  assert_failure
  assert_line --partial '--user is required'
}
