#!/usr/bin/env bats
# Covers `action forge probe`: the questions it asks the active forge, the
# options and token it hands them, the JSON it prints, and what it refuses.
# The forge verbs are stubbed to record their options and answer.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/actions/forge/probe"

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
  export OTHER_TOKEN=other

  ASKED="$BATS_TEST_TMPDIR/asked"
  : > "$ASKED"
  function forge__default_branch() { printf 'main\n'; }
  function forge__run_status() { { @to_json __logged "$1"; println "$__logged"; } >> "$ASKED"; @obj __forge__run_status__out '.carried' true '.state' success '.url' "https://forge/run/1"; println "$__forge__run_status__out"; }
  export -f forge__default_branch forge__run_status
}

@test "probe: asks about the manifest's repository with the active forge's token, and prints the answers" {
  run --separate-stderr main --sha abc
  assert_success
  assert_equal "$(json_of "$output")" '{"forge":"gitlab","default_branch":"main","carried":true,"state":"success","url":"https://forge/run/1"}'
  assert_equal "$(picked "$(sed -n 1p "$ASKED")" owner repo sha token)" '{"owner":"ksoft","repo":"docs","sha":"abc","token":"admin"}'
}

@test "probe: the owner, repository and token variable given reach the question" {
  run --separate-stderr main --sha abc --owner o --repo r --token-env OTHER_TOKEN
  assert_success
  assert_equal "$(picked "$(sed -n 1p "$ASKED")" owner repo token)" '{"owner":"o","repo":"r","token":"other"}'
}

@test "probe: --forge names the forge asked, which answers with its own token" {
  run --separate-stderr main --sha abc --forge github
  assert_success
  assert_equal "$(text_at "$output" .forge)" github
  assert_equal "$(picked "$(sed -n 1p "$ASKED")" forge token)" '{"forge":"github","token":"gh"}'
}

@test "probe: a forge asked by name with no token is asked unauthenticated" {
  unset GITHUB_TOKEN
  run --separate-stderr main --sha abc --forge github
  assert_success
  grep -q "GITHUB_TOKEN is unset; asking github unauthenticated" <<< "$stderr"
  assert_equal "$(text_at "$(sed -n 1p "$ASKED")" .token)" ''
}

@test "probe: a question the forge cannot answer fails the probe" {
  function forge__run_status() { return 1; }
  export -f forge__run_status

  run main --sha abc
  assert_failure
}

@test "probe: --sha is required" {
  run main
  assert_failure
  assert_output --partial "--sha is required"
}

@test "probe: --help prints the usage" {
  run main --help
  assert_success
  assert_output --partial "action forge probe --sha <sha>"
  assert_output --partial "--forge <name>"
}
