#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/vercel/api.sh"

  export VERCEL_TOKEN="tok"
  export VERCEL_ORG_ID="org_1"
  export VERCEL_PROJECT_ID="prj_1"
}

@test "assert_cli: succeeds quietly when vercel is on PATH" {
  function command() { return 0; }
  export -f command

  run vercel_assert_cli
  assert_success
  assert_output ""
}

@test "assert_cli: fails with an ops.lock hint when missing" {
  function command() { return 1; }
  export -f command

  run vercel_assert_cli
  assert_failure
  assert_output --partial "vercel is not installed"
  assert_output --partial "shell/ops install vercel"
  assert_output --partial "runs on Node"
}

@test "require_env: succeeds quietly with the full environment" {
  run vercel_require_env
  assert_success
  assert_output ""
}

@test "require_env: names every missing variable" {
  unset VERCEL_TOKEN VERCEL_PROJECT_ID

  run vercel_require_env
  assert_failure
  assert_output --partial "VERCEL_TOKEN is not set"
  assert_output --partial "VERCEL_PROJECT_ID is not set"
  refute_output --partial "VERCEL_ORG_ID"
}

@test "preview: pulls, builds, and uploads the prebuilt output" {
  function vercel() { echo "ran vercel $*"; }
  export -f vercel

  run vercel_preview "$BATS_TEST_TMPDIR"
  assert_success
  assert_output --partial "ran vercel pull --yes --environment=preview --token tok"
  assert_output --partial "ran vercel build --token tok"
  assert_output --partial "ran vercel deploy --prebuilt --token tok"
}

@test "preview: never passes --prod" {
  function vercel() { echo "ran vercel $*"; }
  export -f vercel

  run vercel_preview "$BATS_TEST_TMPDIR"
  assert_success
  refute_output --partial "--prod "
}

@test "preview: refuses to run without the environment" {
  unset VERCEL_TOKEN
  function vercel() { echo "ran vercel $*"; }
  export -f vercel

  run vercel_preview "$BATS_TEST_TMPDIR"
  assert_failure
  refute_output --partial "ran vercel"
}

@test "preview: requires a project dir" {
  run vercel_preview
  assert_failure
}

@test "production: builds and deploys with --prod" {
  function vercel() { echo "ran vercel $*"; }
  export -f vercel

  run vercel_production "$BATS_TEST_TMPDIR"
  assert_success
  assert_output --partial "ran vercel pull --yes --environment=production --token tok"
  assert_output --partial "ran vercel build --prod --token tok"
  assert_output --partial "ran vercel deploy --prebuilt --prod --token tok"
}

@test "production: refuses to run without the environment" {
  unset VERCEL_ORG_ID
  function vercel() { echo "ran vercel $*"; }
  export -f vercel

  run vercel_production "$BATS_TEST_TMPDIR"
  assert_failure
  refute_output --partial "ran vercel"
}

@test "install_cli: downloads the pinned registry tarball and shims vercel" {
  export VERCEL_CLI_HOME="$BATS_TEST_TMPDIR/cli"
  function http_download() { echo "downloaded $1"; }
  function tar() { echo "ran tar $*"; }
  function self_add_persistent_path() { echo "persisted $1"; }
  export -f http_download tar self_add_persistent_path

  run vercel_install_cli "59.10.0"
  assert_success
  assert_output --partial "downloaded https://registry.npmjs.org/vercel/-/vercel-59.10.0.tgz"
  assert_output --partial "persisted $VERCEL_CLI_HOME/vercel-59.10.0/bin"

  run cat "$VERCEL_CLI_HOME/vercel-59.10.0/bin/vercel"
  assert_output --partial 'exec node'
  assert_output --partial 'package/dist/vc.js'
}

@test "install_cli: skips the download when the shim is already present" {
  export VERCEL_CLI_HOME="$BATS_TEST_TMPDIR/cli"
  mkdir -p "$VERCEL_CLI_HOME/vercel-59.10.0/bin"
  touch "$VERCEL_CLI_HOME/vercel-59.10.0/bin/vercel"
  chmod +x "$VERCEL_CLI_HOME/vercel-59.10.0/bin/vercel"
  function http_download() { echo "downloaded $1"; }
  function self_add_persistent_path() { echo "persisted $1"; }
  export -f http_download self_add_persistent_path

  run vercel_install_cli "59.10.0"
  assert_success
  assert_output --partial "already installed"
  refute_output --partial "downloaded"
}

@test "install_cli: requires a version" {
  run vercel_install_cli
  assert_failure
}
