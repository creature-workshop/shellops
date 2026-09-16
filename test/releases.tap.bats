#!/usr/bin/env bats
# Covers release_publish_tap: the gate below which the tap is not reached,
# the homebrew-tap target it reaches with the tag's commit above it, and what
# refuses it; and release_tap_pipeline_options, what a tag pipeline hands it.
# The target kind's reach is recorded rather than run; test/homebrew.tap.bats
# covers it.
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/tap.sh"

  TMPROOT="$(mktemp -d)"
  WORK="$TMPROOT/work"
  make_repo
  export PROJ="$WORK"
  cd "$WORK" || return 1

  # The commits handed to a reach, one per line, and the last target handed.
  REACHES="$BATS_TEST_TMPDIR/reaches"
  TARGET="$BATS_TEST_TMPDIR/target"
  : > "$REACHES"
  : > "$TARGET"
  targets_reach() { printf '%s\n' "$2" >> "$REACHES"; printf '%s\n' "$1" > "$TARGET"; }
  release_recorded_tag() { echo 1.2.3-rc.1; }
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A repository with one commit on main, tagged 1.2.3-rc.1, 1.2.3 and 1.2.3-beta.2.
make_repo() {
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"; git_w add file; git_w commit -q -m seed
  for tag in 1.2.3-rc.1 1.2.3 1.2.3-beta.2 1.2.3-dev.7; do
    git_w tag -a -m "$tag" "$tag"
  done
}

# The publish options for tag $1, reaching the test tap.
opts() {
  @patch "$(release_tap_options)" '.tag' "$1" '.tap' https://git.test/ksoft/homebrew-tap.git
}

@test "release_publish_tap: a tag below the gate reaches nothing" {
  run release_publish_tap "$(opts 1.2.3-beta.2)"
  assert_success
  assert_output --partial "1.2.3-beta.2 is below the rc gate: the tap is not reached"
  assert_equal "$(cat "$REACHES")" ""

  run release_publish_tap "$(opts 1.2.3-dev.7)"
  assert_success
  assert_equal "$(cat "$REACHES")" ""
}

@test "release_publish_tap: an rc reaches the tap as a homebrew-tap target with the tag's commit" {
  run release_publish_tap "$(opts 1.2.3-rc.1)"
  assert_success
  assert_equal "$(cat "$REACHES")" "$(git_w rev-parse HEAD)"
  assert_equal "$(cat "$TARGET")" "$(@obj '.kind' homebrew-tap '.tap' https://git.test/ksoft/homebrew-tap.git '.outdir' ./dist)"
}

@test "release_publish_tap: a stable tag reaches the tap whatever the gate" {
  run release_publish_tap "$(@set "$(opts 1.2.3)" '.gate' rc)"
  assert_success
  assert_equal "$(@get "$(cat "$TARGET")" '.kind')" homebrew-tap
}

@test "release_publish_tap: the gate is the caller's to set" {
  run release_publish_tap "$(@set "$(opts 1.2.3-beta.2)" '.gate' beta)"
  assert_success
  assert_equal "$(@get "$(cat "$TARGET")" '.tap')" https://git.test/ksoft/homebrew-tap.git
}

@test "release_publish_tap: the download base and the artifact name travel on the target" {
  run release_publish_tap "$(@patch "$(opts 1.2.3-rc.1)" '.asset_url' https://pkgs.test/tool '.artifact' cli)"
  assert_success
  assert_equal "$(@get "$(cat "$TARGET")" '.asset_url')" https://pkgs.test/tool
  assert_equal "$(@get "$(cat "$TARGET")" '.artifact')" cli
}

@test "release_publish_tap: no tap fails before any reach" {
  run release_publish_tap "$(@set "$(release_tap_options)" '.tag' 1.2.3)"
  assert_failure
  assert_output --partial "no tap to publish 1.2.3 to"
  assert_equal "$(cat "$REACHES")" ""
}

@test "release_publish_tap: no tag fails" {
  run release_publish_tap "$(release_tap_options)"
  assert_failure
  assert_output --partial "no tag to publish"
}

@test "release_tap_pipeline_options: the recorded tag and the artifacts file's directory" {
  run release_tap_pipeline_options "$WORK/dist/artifacts.json"
  assert_success
  assert_equal "$(@get "$output" '.tag')" 1.2.3-rc.1
  assert_equal "$(@get "$output" '.outdir')" "$WORK/dist"
  assert_equal "$(@get "$output" '.gate')" rc
  assert_equal "$(@get "$output" '.tap')" ""
}

@test "release_tap_pipeline_options: a version no tag records fails" {
  release_recorded_tag() { error "no tag"; return 1; }
  run release_tap_pipeline_options ""
  assert_failure
}
