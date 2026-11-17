#!/usr/bin/env bats
# Covers `action release publish --tap`: the token it requires, and the
# options it hands releases__release_publish_tap, whose behaviour test/releases.tap.bats
# covers. The action is sourced; its case "$0" guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  releases__release_tap_pipeline_options() { @obj __releases__release_tap_pipeline_options__out '.tag' 1.0.0 '.gate' stable '.tap' '' '.asset_url' '' '.artifact' tool; println "$__releases__release_tap_pipeline_options__out"; }
  releases__release_publish_tap() { printf '%s\n' "$1"; }
  export FORGE_ADMIN_TOKEN=bot
}

@test "publish --tap: hands the tap, and the pipeline's defaults, to the publish" {
  run main publish --tap https://git.test/ksoft/tap.git
  assert_success
  @get tap "$output" '.tap'
  assert_equal "$tap" https://git.test/ksoft/tap.git
  @get gate "$output" '.gate'
  assert_equal "$gate" stable
  @get asset_url "$output" '.asset_url'
  assert_equal "$asset_url" ""
  @get artifact "$output" '.artifact'
  assert_equal "$artifact" tool
}

@test "publish --tap: the gate, the download base and the artifact name are the flags' to set" {
  run main publish --tap https://git.test/ksoft/tap.git --confidence-gate beta --asset-url https://pkgs.test/tool --artifact-name cli
  assert_success
  @get gate "$output" '.gate'
  assert_equal "$gate" beta
  @get asset_url "$output" '.asset_url'
  assert_equal "$asset_url" https://pkgs.test/tool
  @get artifact "$output" '.artifact'
  assert_equal "$artifact" cli
}

@test "publish --tap: without the forge token it stops before publishing" {
  unset FORGE_ADMIN_TOKEN
  run main publish --tap https://git.test/ksoft/tap.git
  assert_failure
  assert_output --partial "FORGE_ADMIN_TOKEN is not set"
}

@test "publish --tap: --tap needs a value" {
  run main publish --tap
  assert_failure
  assert_output --partial "--tap requires a value"
}
