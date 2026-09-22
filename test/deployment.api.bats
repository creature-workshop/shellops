#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  unset SHELLOPS_DEPLOY_TARGET
  source "$SHELLOPS_DIR/lib/deployment/api.sh"
}

@test "selected: defaults to vercel" {
  run deployment__selected
  assert_success
  assert_output "vercel"
}

@test "selected: lowercases a loosely spelled target" {
  SHELLOPS_DEPLOY_TARGET="VERCEL" run deployment__selected
  assert_success
  assert_output "vercel"
}

@test "preview: forwards to the active adaptor with its arguments" {
  function vercel__preview() { echo "ran vercel__preview $*"; }
  export -f vercel__preview

  run deployment__preview path/to/project
  assert_success
  assert_output "ran vercel__preview path/to/project"
}

@test "production: forwards to the active adaptor with its arguments" {
  function vercel__production() { echo "ran vercel__production $*"; }
  export -f vercel__production

  run deployment__production path/to/project
  assert_success
  assert_output "ran vercel__production path/to/project"
}

@test "import: rejects an unknown SHELLOPS_DEPLOY_TARGET value" {
  run import_with_target netlify
  assert_failure
  assert_output --partial "Unknown SHELLOPS_DEPLOY_TARGET value: netlify"
}

import_with_target() {
  export SHELLOPS_DEPLOY_TARGET="$1"
  source "$SHELLOPS_DIR/lib/deployment/api.sh"
}
