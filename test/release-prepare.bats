#!/usr/bin/env bats
# Covers `action release`: which arm each subcommand takes, the arguments
# prepare refuses, and the bare form publishing only once a release was cut.
# The work itself is lib/releases/prepare.sh, covered by
# test/releases.prepare.bats. The action is sourced; its case "$0" guard keeps
# main from running.
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"
  releases__release_prepare() { echo prepare >> "$CALLS"; }
  releases__release_publish() { printf 'publish%s\n' "${1:+ $1}" >> "$CALLS"; }
  releases__release_prepared() { @false __releases__release_prepared__out; println "$__releases__release_prepared__out"; }

  # The options the GitHub pass was handed, for the publish --github cases.
  OPTS="$BATS_TEST_TMPDIR/github-options.json"
  forge__publish_release() { printf '%s\n' "$1" > "$OPTS"; echo github >> "$CALLS"; }
  releases__release_recorded_tag() { echo v1.2.3; }

  export PROJ="$BATS_TEST_TMPDIR"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$PROJ/manifest.json" .org '"ksoft"' .repo '"tool"'
  unset CI_PROJECT_URL
  # The forge of the run is stubbed: where its release of a tag is.
  forge__repository() { echo '{"owner":"ksoft","repo":"tool"}'; }
  forge__release_url() { @copy "$1" "https://forge.test/release"; }
}

# Reads field $1 of the options the GitHub pass was handed.
github_option() {
  @get __github_option__out "$(cat "$OPTS")" "$1" ''
  println "$__github_option__out"
}

@test "prepare: hands off to releases__release_prepare and nothing else" {
  run main prepare
  assert_success
  assert_equal "$(cat "$CALLS")" "prepare"
}

@test "prepare: takes no options but help" {
  run main prepare --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
  assert_equal "$(cat "$CALLS")" ""

  run main prepare --help
  assert_success
  assert_output --partial "Usage: action release"
}

@test "publish: hands off to releases__release_publish alone" {
  run main publish
  assert_success
  assert_equal "$(cat "$CALLS")" "publish"
}

@test "publish: a tag that a certification run cut gets no release from its own pipeline" {
  releases__release_recorded_tag() { echo 0.67.0-4.dev; }

  run main publish
  assert_success
  assert_output --partial "a certification run publishes the release for this tag"
  assert_equal "$(cat "$CALLS")" ""
}

@test "publish: forwards the artifacts file to the forge release" {
  run main publish --artifacts dist/artifacts.json
  assert_success
  assert_equal "$(cat "$CALLS")" "publish dist/artifacts.json"
}

@test "publish --github: needs GITHUB_TOKEN" {
  unset GITHUB_TOKEN
  run main publish --github
  assert_failure
  assert_output --partial "GITHUB_TOKEN is not set"
  assert_equal "$(cat "$CALLS")" ""
}

@test "publish --github: hands the recorded tag, the manifest's repository and the token to the GitHub pass" {
  export GITHUB_TOKEN=tok
  run main publish --github
  assert_success
  assert_equal "$(cat "$CALLS")" "github"
  assert_equal "$(github_option .tag)" v1.2.3
  assert_equal "$(github_option .owner)" ksoft
  assert_equal "$(github_option .repo)" tool
  assert_equal "$(github_option .token)" tok
  assert_equal "$(github_option .gate)" beta
  assert_equal "$(github_option .timeout)" 420
  assert_equal "$(json_of "$(github_option .artifacts)")" "[]"
  assert_equal "$(github_option .body)" "See the full release notes at https://forge.test/release"
}

@test "publish --github: --github-repo names the repository, --confidence-gate and --timeout the gate and the wait" {
  export GITHUB_TOKEN=tok
  run main publish --github --github-repo acme/mirror --confidence-gate stable --timeout 30
  assert_success
  assert_equal "$(github_option .owner)" acme
  assert_equal "$(github_option .repo)" mirror
  assert_equal "$(github_option .gate)" stable
  assert_equal "$(github_option .timeout)" 30
}

@test "publish --github: --notes makes the release notes of the tag the body" {
  export GITHUB_TOKEN=tok
  export FORGE_ADMIN_TOKEN=forge-tok
  releases__mirror__notes() { @copy "$1" "notes of $2 read with $3"; }
  run main publish --github --notes
  assert_success
  assert_equal "$(github_option .body)" "notes of v1.2.3 read with forge-tok"
}

@test "publish --github: --notes needs FORGE_ADMIN_TOKEN" {
  export GITHUB_TOKEN=tok
  unset FORGE_ADMIN_TOKEN
  run main publish --github --notes
  assert_failure
  assert_output --partial "FORGE_ADMIN_TOKEN is not set"
  assert_equal "$(cat "$CALLS")" ""
}

@test "publish --github: a --github-repo that is not owner/repo is refused" {
  export GITHUB_TOKEN=tok
  run main publish --github --github-repo mirror
  assert_failure
  assert_output --partial "--github-repo expects <owner>/<repo>"
  assert_equal "$(cat "$CALLS")" ""
}

@test "publish: an unknown option is refused with the usage" {
  run main publish --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
  assert_equal "$(cat "$CALLS")" ""
}

@test "bare: prepares, and publishes only once a release was cut" {
  run main
  assert_success
  assert_equal "$(cat "$CALLS")" "prepare"

  : > "$CALLS"
  releases__release_prepared() { @true __releases__release_prepared__out; println "$__releases__release_prepared__out"; }
  run main
  assert_success
  assert_equal "$(cat "$CALLS")" "prepare
publish"
}

@test "an unknown subcommand is refused with the usage" {
  run main frobnicate
  assert_failure
  assert_output --partial "Unknown subcommand: frobnicate"
  assert_output --partial "Usage: action release"
  assert_equal "$(cat "$CALLS")" ""
}

@test "--help prints the usage" {
  run main --help
  assert_success
  assert_output --partial "Usage: action release"
}
