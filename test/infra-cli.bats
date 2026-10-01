#!/usr/bin/env bats
# Covers the infra CLI: what it refuses before it touches terraform, and the
# init, plan and apply it runs against the state GitLab manages for the
# project the origin remote names, with terraform, the forge and the remote
# stubbed.
#
# SC2016: the single-quoted $-expressions are for the child shell.
# shellcheck disable=SC2016

setup() {
  load helpers/setup.bash

  LOG="$BATS_TEST_TMPDIR/log"
  : > "$LOG"
  export LOG
}

# Runs the CLI's main in a child shell with terraform, the forge and the origin
# remote stubbed by $1, with GITLAB_TOKEN set unless TOKENLESS says otherwise;
# the remaining arguments are the CLI's. $0 is not the script's own name, so
# sourcing defines main without running it, and the stubs are in place before
# main is called.
infra() {
  local stubs="$1"
  shift
  with_token bash -c '
source "$SHELLOPS_DIR/cli/infra"
'"$stubs"'
main "$@"
' infra-under-test "$@"
}

with_token() {
  if [ "${TOKENLESS-0}" = 1 ]; then
    env -u GITLAB_TOKEN SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" LOG="$LOG" "$@"
  else
    env GITLAB_TOKEN=glpat-x SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" LOG="$LOG" "$@"
  fi
}

# terraform records its arguments and the backend credentials it was handed;
# the forge answers a user and records the options it was asked with; origin
# is a nested project on an example GitLab.
STUBS='
terraform() { printf "terraform %s\n" "$*" >> "$LOG"; printf "credentials %s:%s\n" "${TF_HTTP_USERNAME-}" "${TF_HTTP_PASSWORD-}" >> "$LOG"; }
forge__current_user() { printf "forge %s\n" "$1" >> "$LOG"; printf "blizz\n"; }
git__remotes__host() { printf "gitlab.example.com\n"; }
git__remotes__path() { printf "group/sub/repo\n"; }
'

STATE="https://gitlab.example.com/api/v4/projects/group%2Fsub%2Frepo/terraform/state/repo"

@test "infra --help: prints the usage" {
  run infra "$STUBS" --help
  assert_success
  assert_output --partial "Usage: ops infra"
}

@test "infra: refuses an option it does not know" {
  run infra "$STUBS" --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
}

@test "infra: refuses to run without terraform on PATH" {
  run infra 'PATH=/nonexistent'
  assert_failure
  assert_output --partial "terraform is not on PATH"
  assert_equal "$(cat "$LOG")" ""
}

@test "infra: refuses to run without GITLAB_TOKEN" {
  TOKENLESS=1 run infra "$STUBS"
  assert_failure
  assert_output --partial "GITLAB_TOKEN is not set"
  assert_equal "$(cat "$LOG")" ""
}

@test "infra: refuses to run when the clone has no origin remote" {
  run infra "$STUBS"'
git__remotes__host() { return 1; }
'
  assert_failure
  assert_output --partial "no origin remote"
  assert_equal "$(cat "$LOG")" ""
}

@test "infra: initializes the backend against the project's state, then plans" {
  run infra "$STUBS"
  assert_success
  assert_output --partial "planned"

  run cat "$LOG"
  assert_line --partial "terraform -chdir=$SHELLOPS_DIR/.ops/infra init -input=false -reconfigure -backend-config=address=$STATE -backend-config=lock_address=$STATE/lock -backend-config=unlock_address=$STATE/lock -backend-config=lock_method=POST -backend-config=unlock_method=DELETE"
  assert_line --partial "terraform -chdir=$SHELLOPS_DIR/.ops/infra plan -input=false"
  refute_line --partial "apply"
}

@test "infra --apply: applies instead of planning" {
  run infra "$STUBS" --apply
  assert_success
  assert_output --partial "applied"

  run cat "$LOG"
  assert_line --partial "terraform -chdir=$SHELLOPS_DIR/.ops/infra apply -input=false -auto-approve"
  refute_line --partial " plan "
}

@test "infra: hands the backend the token and the user GitLab says it belongs to" {
  run infra "$STUBS"
  assert_success

  run cat "$LOG"
  assert_line --partial "credentials blizz:glpat-x"
}

@test "infra: asks the GitLab at the origin's host which user the token is" {
  run infra "$STUBS"
  assert_success

  run cat "$LOG"
  assert_line --partial "https://gitlab.example.com"
  assert_line --partial "glpat-x"
}
