#!/usr/bin/env bats
# Covers lib/releases/record/api.sh: latest and stable read from the lock,
# or from a manifest.json that still carries them; each set in the lock
# alone; a version recorded the way a release does; and the record copied
# into the lock once from a manifest declaration.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/releases/record/api.sh"

  TMPROOT="$(mktemp -d)"
  WORK="$TMPROOT/work"
  mkdir -p "$WORK"
  releases__record__set_latest 1.2.0-dev.7 "$WORK"
  export PROJ="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

@test "releases__record__get_latest and releases__record__get_stable: from the lock, else from a manifest.json that still carries them, and a refusal when neither does" {
  assert_equal "$(releases__record__get_latest)" "1.2.0-dev.7"

  rm "$WORK/.ops/lock"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$WORK/manifest.json" .latest '"0.9.0"' .stable '"0.8.0"'
  assert_equal "$(releases__record__get_latest)" "0.9.0"
  assert_equal "$(releases__record__get_stable)" "0.8.0"

  rm "$WORK/manifest.json"
  run releases__record__get_latest
  assert_failure
}

@test "releases__record__set_latest and releases__record__set_stable: each writes its field to the lock, beside what the lock already holds, and the manifest.json beside it is left alone" {
  printf '{"latest":"0.9.0"}\n' > "$WORK/manifest.json"
  self__lock__set_seeds 42 43 "$WORK"
  releases__record__set_latest 1.3.0
  releases__record__set_stable 1.1.0 "$WORK"

  assert_equal "$(releases__record__get_latest "$WORK")" "1.3.0"
  assert_equal "$(releases__record__get_stable)" "1.1.0"
  assert_equal "$(self__lock__seed doc "$WORK")" "42"
  assert_equal "$(json_of "$(cat "$WORK/manifest.json")")" '{"latest":"0.9.0"}'
}

@test "releases__record__set_version: a release moves latest and stable, and a prerelease moves latest alone" {
  releases__record__set_version 1.3.0 "$WORK"
  assert_equal "$(releases__record__get_latest)" "1.3.0"
  assert_equal "$(releases__record__get_stable)" "1.3.0"

  releases__record__set_version 1.4.0-rc.1 "$WORK"
  assert_equal "$(releases__record__get_latest)" "1.4.0-rc.1"
  assert_equal "$(releases__record__get_stable)" "1.3.0"
}

@test "releases__record__copy_from_manifest: copies latest, stable and releases into the lock once from the manifest declaration, and nothing when the lock already records latest or no manifest is declared" {
  FRESH="$TMPROOT/fresh"
  mkdir -p "$FRESH/.ops/config"
  printf 'latest: 1.4.0-dev.2\nstable: 1.3.0\nreleases: 7\n' > "$FRESH/.ops/config/manifest.yaml"

  run releases__record__copy_from_manifest "$FRESH"
  assert_success
  assert_output "true"
  assert_equal "$(releases__record__get_latest "$FRESH")" "1.4.0-dev.2"
  assert_equal "$(releases__record__get_stable "$FRESH")" "1.3.0"
  @get releases "$(self__lock__get_section release "$FRESH")" '.releases'
  assert_equal "$releases" "7"

  run releases__record__copy_from_manifest "$FRESH"
  assert_output "false"

  BARE="$TMPROOT/bare"
  mkdir -p "$BARE"
  run releases__record__copy_from_manifest "$BARE"
  assert_success
  assert_output "false"
}
