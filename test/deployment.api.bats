#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  unset SHELLOPS_DEPLOY_TARGET
  source "$SHELLOPS_DIR/lib/deployment/api.sh"
}

@test "selected: defaults to vercel" {
  run deployment_selected
  assert_success
  assert_output "vercel"
}

@test "selected: lowercases a loosely spelled target" {
  SHELLOPS_DEPLOY_TARGET="VERCEL" run deployment_selected
  assert_success
  assert_output "vercel"
}

@test "preview: forwards to the active adaptor with its arguments" {
  function vercel_preview() { echo "ran vercel_preview $*"; }
  export -f vercel_preview

  run deployment_preview path/to/project
  assert_success
  assert_output "ran vercel_preview path/to/project"
}

@test "production: forwards to the active adaptor with its arguments" {
  function vercel_production() { echo "ran vercel_production $*"; }
  export -f vercel_production

  run deployment_production path/to/project
  assert_success
  assert_output "ran vercel_production path/to/project"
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
