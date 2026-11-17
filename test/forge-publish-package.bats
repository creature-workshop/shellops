#!/usr/bin/env bats
# Covers `action forge publish-package`: the files it publishes and the sums
# beside them, the package and owner each upload names, what a rerun counts
# as already there, and what it refuses. forgejo__upload_package_file is
# stubbed to record the options it is handed.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/actions/forge/publish-package"

  cd "$BATS_TEST_TMPDIR" || exit 1
  export PROJ="$BATS_TEST_TMPDIR"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$PROJ/manifest.json" .org '"ksoft"' .repo '"tool"'
  export FORGEJO_PACKAGE_TOKEN=tok

  # One line per upload: the owner, package, version, file name, path and token.
  export UPLOAD_LOG="$BATS_TEST_TMPDIR/uploads.log"
  # File names the registry already holds, one per line.
  export HELD="$BATS_TEST_TMPDIR/held"
  : > "$HELD"
  forgejo__upload_package_file() {
    @get __setup__owner "$1" '.owner'
    @get __setup__package "$1" '.package'
    @get __setup__version "$1" '.version'
    @get __setup__filename "$1" '.filename'
    @get __setup__filepath "$1" '.filepath'
    @get __setup__token "$1" '.token'
    printf '%s %s %s %s %s %s\n' "$__setup__owner" "$__setup__package" "$__setup__version" "$__setup__filename" "$__setup__filepath" "$__setup__token" >> "$UPLOAD_LOG"
    if @get __setup__first "$1" '.filename'; grep -qx "$__setup__first" "$HELD"; then @false __setup__out; println "$__setup__out"; else @true __setup__out; println "$__setup__out"; fi
  }

  DIST="$BATS_TEST_TMPDIR/dist"
  mkdir -p "$DIST"
  printf 'aaa\n' > "$DIST/tool-1.0.0-x86_64.tar.gz"
  printf 'bbb\n' > "$DIST/tool-1.0.0-aarch64.tar.gz"
  tarball__save_artifacts "$DIST" "$DIST/tool-1.0.0-x86_64.tar.gz" "$DIST/tool-1.0.0-aarch64.tar.gz" > /dev/null
}

@test "publish-package: publishes every file in the manifest and their sums under the manifest's org and repo" {
  run main --version 1.0.0-dev.2 --artifacts "$DIST/artifacts.json"
  assert_success
  assert_equal "$(cat "$UPLOAD_LOG")" "ksoft tool 1.0.0-dev.2 tool-1.0.0-x86_64.tar.gz $DIST/tool-1.0.0-x86_64.tar.gz tok
ksoft tool 1.0.0-dev.2 tool-1.0.0-aarch64.tar.gz $DIST/tool-1.0.0-aarch64.tar.gz tok
ksoft tool 1.0.0-dev.2 SHA256SUMS $DIST/SHA256SUMS tok"
  assert_output --partial "Published ksoft/tool 1.0.0-dev.2 on Forgejo: 3 uploaded, 0 already there"
  [ "$(wc -l < "$DIST/SHA256SUMS")" -eq 2 ]
}

@test "publish-package: --package and --owner name the package instead" {
  run main --version 1.0.0 --package insights --owner acme --artifacts "$DIST/artifacts.json"
  assert_success
  grep -q "^acme insights 1.0.0 tool-1.0.0-x86_64.tar.gz" "$UPLOAD_LOG"
}

@test "publish-package: files the registry already holds are counted, not failed" {
  printf 'tool-1.0.0-x86_64.tar.gz\nSHA256SUMS\n' > "$HELD"

  run main --version 1.0.0 --artifacts "$DIST/artifacts.json"
  assert_success
  assert_output --partial "tool-1.0.0-x86_64.tar.gz is already in the registry"
  assert_output --partial "1 uploaded, 2 already there"
}

@test "publish-package: direct paths and the manifest accumulate" {
  printf 'ccc\n' > "$DIST/extra.tar.gz"
  run main --version 1.0.0 --artifacts "$DIST/artifacts.json" "$DIST/extra.tar.gz"
  assert_success
  [ "$(wc -l < "$UPLOAD_LOG")" -eq 4 ]
  grep -q " extra.tar.gz $DIST/extra.tar.gz tok$" "$UPLOAD_LOG"
}

@test "publish-package: without --version it fails" {
  run main --artifacts "$DIST/artifacts.json"
  assert_failure
  assert_output --partial "--version is required"
  [ ! -f "$UPLOAD_LOG" ]
}

@test "publish-package: without FORGEJO_PACKAGE_TOKEN it fails" {
  unset FORGEJO_PACKAGE_TOKEN
  run main --version 1.0.0 --artifacts "$DIST/artifacts.json"
  assert_failure
  assert_output --partial "FORGEJO_PACKAGE_TOKEN"
}

@test "publish-package: with nothing to publish it fails" {
  run main --version 1.0.0
  assert_failure
  assert_output --partial "nothing to publish"
}

@test "publish-package: an artifacts file that does not exist publishes nothing and succeeds" {
  run main --version 1.0.0 --artifacts "$DIST/absent.json"
  assert_success
  assert_output --partial "nothing to publish"
  [ ! -f "$UPLOAD_LOG" ]
}

@test "publish-package: a manifest naming a missing file fails before any upload" {
  echo "[\"$DIST/gone.tar.gz\"]" > "$DIST/artifacts.json"
  run main --version 1.0.0 --artifacts "$DIST/artifacts.json"
  assert_failure
  [ ! -f "$UPLOAD_LOG" ]
}

@test "publish-package: a directory is refused with a pointer at packaging it in the build" {
  mkdir -p "$DIST/bundle"
  run main --version 1.0.0 "$DIST/bundle"
  assert_failure
  assert_output --partial "is a directory"
  [ ! -f "$UPLOAD_LOG" ]
  [ ! -f "$BATS_TEST_TMPDIR/SHA256SUMS" ]
}

@test "publish-package: an unknown option prints the usage and fails" {
  run main --version 1.0.0 --bogus
  assert_failure
  assert_output --partial "Unknown option: --bogus"
}
