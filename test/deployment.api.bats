#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  unset SHELLOPS_DEPLOY_TARGET
  source "$SHELLOPS_DIR/lib/deployment/api.sh"
}

@test "targets: vercel alone when nothing is declared and the variable is unset" {
  run deployment__targets
  assert_success
  @arr names vercel
  assert_output "$names"
}

@test "targets: the variable names one target, lowercased" {
  SHELLOPS_DEPLOY_TARGET="VERCEL" run deployment__targets
  assert_success
  @arr names vercel
  assert_output "$names"
}

@test "targets: the declaration names the list when the variable is unset, an unknown name in it fails naming the targets there are, and the variable wins when set" {
  TEST_PROJ="$(mktemp -d)"
  mkdir -p "$TEST_PROJ/.ops/config"
  printf 'targets:\n  - vercel\n' > "$TEST_PROJ/.ops/config/deployment.yaml"

  PROJ="$TEST_PROJ" run deployment__targets
  assert_success
  @arr names vercel
  assert_output "$names"

  printf 'targets:\n  - vercel\n  - netlify\n' > "$TEST_PROJ/.ops/config/deployment.yaml"
  PROJ="$TEST_PROJ" run deployment__targets
  assert_failure
  assert_output --partial "Unknown deployment target: netlify. Expected one of: vercel."

  PROJ="$TEST_PROJ" SHELLOPS_DEPLOY_TARGET="vercel" run deployment__targets
  assert_success
  @arr names vercel
  assert_output "$names"
  rm -rf "$TEST_PROJ"
}

@test "names: lists the loaded targets, vercel first" {
  run deployment__names
  assert_success
  @arr names vercel
  assert_output "$names"
}

@test "preview: forwards to the target named with its arguments" {
  function vercel__preview() { echo "ran vercel__preview $*"; }
  export -f vercel__preview

  run deployment__preview vercel path/to/project
  assert_success
  assert_output "ran vercel__preview path/to/project"
}

@test "production: forwards to the target named with its arguments" {
  function vercel__production() { echo "ran vercel__production $*"; }
  export -f vercel__production

  run deployment__production vercel path/to/project
  assert_success
  assert_output "ran vercel__production path/to/project"
}

@test "preview_url: forwards to the target named" {
  run deployment__preview_url vercel "$(printf 'building\nhttps://site-abc.vercel.app\n')"
  assert_success
  assert_output "https://site-abc.vercel.app"
}

@test "needs: the programs the target named runs" {
  function vercel__needs() { @arr __vercel__needs__out vercel node; println "$__vercel__needs__out"; }
  export -f vercel__needs

  run deployment__needs vercel
  assert_success
  @arr names vercel node
  assert_output "$names"
}

@test "declared_needs: the programs every declared target runs, each once" {
  function vercel__needs() { @arr __vercel__needs__out vercel node vercel; println "$__vercel__needs__out"; }
  export -f vercel__needs

  run deployment__declared_needs
  assert_success
  @arr names vercel node
  assert_output "$names"
}

@test "assert_needs: passes when every program the target runs is on the PATH" {
  function vercel__needs() { @arr __vercel__needs__out sh; println "$__vercel__needs__out"; }
  export -f vercel__needs

  run deployment__assert_needs vercel
  assert_success
  assert_output ""
}

@test "assert_needs: stops a deploy whose program is off the PATH, naming what installs it" {
  function vercel__needs() { @arr __vercel__needs__out sh no-such-program-for-this-test; println "$__vercel__needs__out"; }
  export -f vercel__needs

  run deployment__assert_needs vercel
  assert_failure
  assert_output --partial "vercel needs no-such-program-for-this-test; install with ops install no-such-program-for-this-test"
}
