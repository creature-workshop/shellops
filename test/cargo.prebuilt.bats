#!/usr/bin/env bats
# Covers lib/cargo/prebuilt.sh: the archive URL a release template names,
# and the binary installed out of that archive. curl is a stub that copies a
# tarball built here to the path http__download asks for, so no network.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/cargo/prebuilt.sh"
  __http__RETRIES=1
  __http__COOLDOWN_SECS=0
  BIN_DIR="$BATS_TEST_TMPDIR/cargo/bin"
}

# An archive at $1 holding an executable script named $2, under the
# directory $3 inside the archive ("" for the archive's root), beside a
# README, compressed as the archive's extension says.
build_archive() {
  local root="$BATS_TEST_TMPDIR/build" flag
  rm -rf "$root"
  mkdir -p "$root/${3:-.}"
  printf '#!/bin/sh\necho %s ran\n' "$2" > "$root/${3:-.}/$2"
  printf 'readme\n' > "$root/${3:-.}/README.md"
  case "$1" in
    *.xz) flag=J ;;
    *)    flag=z ;;
  esac
  tar -c${flag}f "$1" -C "$root" .
}

# A curl that serves $ARCHIVE for whatever URL it is given, at the -o path,
# and records the URL.
serve_archive() {
  export ARCHIVE="$1"
  curl() {
    printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"
    while [ $# -gt 0 ]; do
      if [ "$1" = "-o" ]; then cp "$ARCHIVE" "$2"; fi
      shift
    done
  }
}

@test "cargo__prebuilt__url: every { version } and { target } in the template is replaced" {
  run cargo__prebuilt__url \
    'https://github.com/nextest-rs/nextest/releases/download/cargo-nextest-{ version }/cargo-nextest-{ version }-{ target }.tar.gz' \
    0.9.144 x86_64-unknown-linux-musl
  assert_success
  assert_output 'https://github.com/nextest-rs/nextest/releases/download/cargo-nextest-0.9.144/cargo-nextest-0.9.144-x86_64-unknown-linux-musl.tar.gz'
}

@test "cargo__prebuilt__install: the binary at the archive's root lands in the bin dir, executable, and the work tree is gone" {
  build_archive "$BATS_TEST_TMPDIR/tool.tar.gz" cargo-nextest ""
  serve_archive "$BATS_TEST_TMPDIR/tool.tar.gz"

  run cargo__prebuilt__install cargo-nextest "https://github.com/o/r/releases/download/v1/tool.tar.gz" "$BIN_DIR"
  assert_success
  [ -x "$BIN_DIR/cargo-nextest" ]
  assert_equal "$("$BIN_DIR/cargo-nextest")" "cargo-nextest ran"
  [ ! -e "$BIN_DIR/README.md" ]
  grep -q 'https://github.com/o/r/releases/download/v1/tool.tar.gz' "$BATS_TEST_TMPDIR/argv"
}

@test "cargo__prebuilt__install: a binary nested in a directory of the archive is found wherever it sits, from a .tar.xz too" {
  build_archive "$BATS_TEST_TMPDIR/tool.tar.xz" cargo-zigbuild "cargo-zigbuild-x86_64-unknown-linux-musl"
  serve_archive "$BATS_TEST_TMPDIR/tool.tar.xz"

  run cargo__prebuilt__install cargo-zigbuild "https://github.com/o/r/releases/download/v1/tool.tar.xz" "$BIN_DIR"
  assert_success
  [ -x "$BIN_DIR/cargo-zigbuild" ]
  [ ! -d "$BIN_DIR/cargo-zigbuild-x86_64-unknown-linux-musl" ]
}

@test "cargo__prebuilt__install: the download goes through the mirror OPS_DOWNLOAD_MIRROR names" {
  build_archive "$BATS_TEST_TMPDIR/tool.tar.gz" cargo-audit ""
  serve_archive "$BATS_TEST_TMPDIR/tool.tar.gz"
  export OPS_DOWNLOAD_MIRROR="http://cache.ci.svc"

  run cargo__prebuilt__install cargo-audit "https://github.com/o/r/releases/download/v1/tool.tgz" "$BIN_DIR"
  assert_success
  grep -q 'http://cache.ci.svc/o/r/releases/download/v1/tool.tgz' "$BATS_TEST_TMPDIR/argv"
  run ! grep -q 'github.com' "$BATS_TEST_TMPDIR/argv"
}

@test "cargo__prebuilt__install: fails, naming the archive and the binary, when the archive holds no file of that name" {
  build_archive "$BATS_TEST_TMPDIR/tool.tar.gz" something-else ""
  serve_archive "$BATS_TEST_TMPDIR/tool.tar.gz"

  run cargo__prebuilt__install cargo-nextest "https://github.com/o/r/releases/download/v1/tool.tar.gz" "$BIN_DIR"
  assert_failure
  assert_output --partial "holds no file named cargo-nextest"
  [ ! -e "$BIN_DIR/cargo-nextest" ]
}

@test "cargo__prebuilt__install: a failed download fails the install and installs nothing" {
  curl() { return 22; }

  run cargo__prebuilt__install cargo-nextest "https://github.com/o/r/releases/download/v1/tool.tar.gz" "$BIN_DIR"
  assert_failure
  [ ! -e "$BIN_DIR/cargo-nextest" ]
}
