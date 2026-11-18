#!/usr/bin/env bats
# Covers `action tectonic build`: which outputs it builds, where the PDFs and
# the page renders go, and the flags it takes and refuses. tectonic and
# pdftoppm are stubs on PATH that record their calls.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/tectonic/fixtures.sh"

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/tectonic/build"

  export PATH="$TEST_DIR/fixtures/tectonic/bin:$TEST_DIR/fixtures/poppler/bin:$PATH"
  export TOOL_STUB_LOG="$BATS_TEST_TMPDIR/stubs.log"
  export TECTONIC_HOME="$BATS_TEST_TMPDIR/tools/tectonic"

  DOC="$(tectonic__fixture_document "$BATS_TEST_TMPDIR/doc")"
  cd "$DOC"
}

@test "tectonic build: builds the named output into build/<output>/ and no other" {
  run main report
  assert_success
  [ -f "$DOC/build/report/report.pdf" ]
  [ ! -e "$DOC/build/report.draft" ]
  grep -q "tectonic -X build --target report" "$TOOL_STUB_LOG"
}

@test "tectonic build: with no output named, builds every output the Tectonic.toml declares" {
  run main
  assert_success
  [ -f "$DOC/build/report/report.pdf" ]
  [ -f "$DOC/build/report.draft/report.pdf" ]
}

@test "tectonic build: --snapshots renders the pages of each output under <dir>/<output>/" {
  run main --snapshots snapshots report
  assert_success
  [ -f "$DOC/snapshots/report/page-1.png" ]
  grep -q "pdftoppm -r 110 -png ./build/report/report.pdf snapshots/report/page" "$TOOL_STUB_LOG"
}

@test "tectonic build: without --snapshots no page is rendered" {
  run main report
  assert_success
  run grep -q "pdftoppm" "$TOOL_STUB_LOG"
  assert_failure
}

@test "tectonic build: an output the Tectonic.toml does not declare fails" {
  run main missing
  assert_failure
  assert_output --partial "declares no output named missing"
}

@test "tectonic build: an unknown flag fails" {
  run main --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
}
