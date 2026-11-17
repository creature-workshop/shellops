#!/usr/bin/env bats
# Covers `action forge attach-artifacts`: the manifest and direct paths it
# attaches, the options each upload carries, and what it refuses.
# forge__upload_artifact is stubbed to record the options it is handed.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/actions/forge/attach-artifacts"

  export PROJ="$BATS_TEST_TMPDIR"
  echo '{"org":"ksoft","repo":"docs"}' > "$PROJ/manifest.json"
  export FORGE_ADMIN_TOKEN=tok
  export SHELLOPS_FORGE=gitlab

  # One line per upload: the tag, file name, file path and token it was handed.
  export UPLOAD_LOG="$BATS_TEST_TMPDIR/uploads.log"
  function forge__upload_artifact() {
    @get __setup__tag_name "$1" '.tag_name'
    @get __setup__filename "$1" '.filename'
    @get __setup__filepath "$1" '.filepath'
    @get __setup__token "$1" '.token'
    printf '%s %s %s %s\n' "$__setup__tag_name" "$__setup__filename" "$__setup__filepath" "$__setup__token" >> "$UPLOAD_LOG"
    echo '{"id":1}'
  }
  export -f forge__upload_artifact

  DIST="$BATS_TEST_TMPDIR/dist"
  mkdir -p "$DIST"
  printf 'pdf\n' > "$DIST/report.pdf"
  printf 'pdf\n' > "$DIST/one-pager.pdf"
  tarball__save_artifacts "$DIST" "$DIST/report.pdf" "$DIST/one-pager.pdf" > /dev/null
}

@test "attach-artifacts: attaches every path in the manifest to the tag's release" {
  run main --tag v1.2.3 --artifacts "$DIST/artifacts.json"
  assert_success
  assert_output --partial "Attached 2 artifact(s) to release v1.2.3"
  [ "$(wc -l < "$UPLOAD_LOG")" -eq 2 ]
  grep -qx "v1.2.3 report.pdf $DIST/report.pdf tok" "$UPLOAD_LOG"
  grep -qx "v1.2.3 one-pager.pdf $DIST/one-pager.pdf tok" "$UPLOAD_LOG"
}

@test "attach-artifacts: direct paths and the manifest accumulate" {
  printf 'pdf\n' > "$DIST/extra.pdf"
  run main --tag v1 --artifacts "$DIST/artifacts.json" "$DIST/extra.pdf"
  assert_success
  [ "$(wc -l < "$UPLOAD_LOG")" -eq 3 ]
  grep -qx "v1 extra.pdf $DIST/extra.pdf tok" "$UPLOAD_LOG"
}

@test "attach-artifacts: without --tag it fails" {
  run main --artifacts "$DIST/artifacts.json"
  assert_failure
  assert_output --partial "--tag is required"
  [ ! -f "$UPLOAD_LOG" ]
}

@test "attach-artifacts: with nothing to attach it fails" {
  run main --tag v1
  assert_failure
  assert_output --partial "nothing to attach"
}

@test "attach-artifacts: without FORGE_ADMIN_TOKEN it fails" {
  unset FORGE_ADMIN_TOKEN
  run main --tag v1 --artifacts "$DIST/artifacts.json"
  assert_failure
  assert_output --partial "FORGE_ADMIN_TOKEN"
}

@test "attach-artifacts: an artifacts file that does not exist attaches nothing and succeeds" {
  run main --tag v1 --artifacts "$DIST/absent.json"
  assert_success
  assert_output --partial "nothing to attach"
  [ ! -f "$UPLOAD_LOG" ]
}

@test "attach-artifacts: a manifest naming a missing file fails before any upload" {
  echo "[\"$DIST/gone.pdf\"]" > "$DIST/artifacts.json"
  run main --tag v1 --artifacts "$DIST/artifacts.json"
  assert_failure
  [ ! -f "$UPLOAD_LOG" ]
}

@test "attach-artifacts: on a forge that does not key releases by tag it refuses" {
  export SHELLOPS_FORGE=forgejo
  run main --tag v1 --artifacts "$DIST/artifacts.json"
  assert_failure
  assert_output --partial "only the gitlab forge"
  [ ! -f "$UPLOAD_LOG" ]
}

@test "attach-artifacts: a directory is refused with a pointer at packaging it in the build" {
  mkdir -p "$DIST/bundle"
  run main --tag v1 "$DIST/bundle"
  assert_failure
  assert_output --partial "is a directory"
  [ ! -f "$UPLOAD_LOG" ]
}

@test "attach-artifacts: an unknown option prints the usage and fails" {
  run main --tag v1 --bogus
  assert_failure
  assert_output --partial "Unknown option: --bogus"
}
