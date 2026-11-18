#!/usr/bin/env bats
# Covers lib/tectonic: the install layout, compiling a LaTeX document and
# building an output of a Tectonic document.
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


@test "tectonic__build: builds the named output of the document in the directory, with the package cache under the cache home, and prints only the PDF path" {
  DOC="$(tectonic__fixture_document "$BATS_TEST_TMPDIR/doc")"
  run --separate-stderr tectonic__build "$DOC" report
  assert_success
  assert_output "$DOC/build/report/report.pdf"
  [ -f "$DOC/build/report/report.pdf" ]
  grep -q "tectonic -X build --target report" "$TOOL_STUB_LOG"
  grep -q "XDG_CACHE_HOME=$TECTONIC_HOME/cache" "$TOOL_STUB_LOG"
}

@test "tectonic__build: prints the PDF as Tectonic names it, without what follows the last dot in the output name" {
  DOC="$(tectonic__fixture_document "$BATS_TEST_TMPDIR/doc")"
  run --separate-stderr tectonic__build "$DOC" report.draft
  assert_success
  assert_output "$DOC/build/report.draft/report.pdf"
  [ -f "$DOC/build/report.draft/report.pdf" ]
}

@test "tectonic__build: fails when the document declares no output of that name" {
  DOC="$(tectonic__fixture_document "$BATS_TEST_TMPDIR/doc")"
  run tectonic__build "$DOC" missing
  assert_failure
  assert_output --partial "declares no output named missing"
}

@test "tectonic__build: fails when the directory does not exist" {
  run tectonic__build "$BATS_TEST_TMPDIR/absent" report
  assert_failure
}

@test "tectonic__outputs: prints the names of the outputs the Tectonic.toml declares, and not the name of the document" {
  DOC="$(tectonic__fixture_document "$BATS_TEST_TMPDIR/doc")"
  run tectonic__outputs "$DOC"
  assert_success
  assert_struct '["report","report.draft"]'
}

@test "tectonic__outputs: fails when the directory has no Tectonic.toml" {
  mkdir -p "$BATS_TEST_TMPDIR/empty"
  run tectonic__outputs "$BATS_TEST_TMPDIR/empty"
  assert_failure
  assert_output --partial "has no Tectonic.toml"
}
