#!/usr/bin/env bats
# Covers lib/tectonic: the install layout and compiling a LaTeX document.
# tectonic is a stub on PATH that records its calls.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/tectonic/api.sh"
  import "$SHELLOPS_DIR/lib/tectonic/fixtures.sh"

  export PATH="$TEST_DIR/fixtures/tectonic/bin:$PATH"
  export TOOL_STUB_LOG="$BATS_TEST_TMPDIR/stubs.log"
  export TECTONIC_HOME="$BATS_TEST_TMPDIR/tools/tectonic"
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  TEX="$(tectonic__fixture_source "$BATS_TEST_TMPDIR/src")"
  OUT="$BATS_TEST_TMPDIR/dist"
}

@test "tectonic__tarball_name: names the static musl build for the host arch on Linux" {
  [ "$(uname -s)" = "Linux" ] || skip "Linux naming"
  run tectonic__tarball_name 0.15.0
  assert_success
  assert_output "tectonic-0.15.0-$(uname -m)-unknown-linux-musl.tar.gz"
}

@test "tectonic__installed: false until the binary sits in the version's install dir, then true" {
  [ "$(tectonic__installed 0.15.0)" = false ]
  mkdir -p "$TECTONIC_HOME/tectonic-0.15.0"
  printf '#!/bin/sh\n' > "$TECTONIC_HOME/tectonic-0.15.0/tectonic"
  chmod +x "$TECTONIC_HOME/tectonic-0.15.0/tectonic"
  [ "$(tectonic__installed 0.15.0)" = true ]
}

@test "tectonic__install: without a version it fails, since ops.lock is the one pin" {
  run tectonic__install ""
  assert_failure
  assert_output --partial "ops.lock pins it"
}

@test "tectonic__cache_home: sits inside the Tectonic home so the tools cache carries the packages" {
  [ "$(tectonic__cache_home)" = "$TECTONIC_HOME/cache" ]
}

@test "tectonic__compile: runs tectonic into the outdir with the package cache under the cache home, and prints only the PDF path" {
  run --separate-stderr tectonic__compile "$TEX" "$OUT"
  assert_success
  assert_output "$OUT/report.pdf"
  [ -f "$OUT/report.pdf" ]
  grep -q "tectonic -X compile --outdir $OUT $TEX" "$TOOL_STUB_LOG"
  grep -q "XDG_CACHE_HOME=$TECTONIC_HOME/cache" "$TOOL_STUB_LOG"
}
