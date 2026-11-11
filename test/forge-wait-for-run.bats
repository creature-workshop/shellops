#!/usr/bin/env bats
# Covers `action forge wait-for-run`: the options it hands forge__wait_for_run,
# which token it picks for which forge, and what it refuses.
# forge__wait_for_run is stubbed to print the options it is handed.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/actions/forge/wait-for-run"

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
  export GITHUB_TOKEN=gh
  export FORGEJO_TOKEN=fj
  unset GITLAB_TOKEN OTHER_TOKEN

  function forge__wait_for_run() {
    @to_json __logged "$1"; println "$__logged"
  }
  export -f forge__wait_for_run
}

@test "wait-for-run: hands the commit and the manifest's repository to the active forge with its token" {
  run --separate-stderr main --sha abc
  assert_success
  assert_line '{"forge":"gitlab","host":"","owner":"ksoft","repo":"docs","sha":"abc","timeout_seconds":1800,"interval_seconds":15,"grace_seconds":120,"token":"admin"}'
}

@test "wait-for-run: every flag reaches the options" {
  run --separate-stderr main --sha abc --forge github --owner o --repo r --host https://gitlab.com --timeout 60 --interval 5 --grace 10
  assert_success
  assert_line '{"forge":"github","host":"https://gitlab.com","owner":"o","repo":"r","sha":"abc","timeout_seconds":60,"interval_seconds":5,"grace_seconds":10,"token":"gh"}'
}

@test "wait-for-run: a forge that is not the active one takes its own token" {
  run --separate-stderr main --sha abc --forge forgejo
  assert_success
  assert_line --partial '"forge":"forgejo"'
  assert_line --partial '"token":"fj"'
}

@test "wait-for-run: --token-env names the variable to read" {
  export OTHER_TOKEN=other
  run --separate-stderr main --sha abc --forge github --token-env OTHER_TOKEN
  assert_success
  assert_line --partial '"token":"other"'
}

@test "wait-for-run: an unset token asks unauthenticated and says so" {
  unset GITHUB_TOKEN
  run --separate-stderr main --sha abc --forge github
  assert_success
  grep -q "GITHUB_TOKEN is unset; asking github unauthenticated" <<< "$stderr"
  assert_line --partial '"token":""'
}

@test "wait-for-run: without --sha it fails" {
  run --separate-stderr main --forge github
  assert_failure
  grep -q -- "--sha is required" <<< "$stderr"
}

@test "wait-for-run: an unknown flag fails" {
  run --separate-stderr main --sha abc --bogus
  assert_failure
  grep -q -- "Unknown option: --bogus" <<< "$stderr"
}
