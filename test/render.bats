#!/usr/bin/env bats
# Covers `action render`: which sources a path contributes, how each kind is
# rendered, the artifacts.json it leaves behind, and the flags it takes and
# refuses. tectonic and pandoc are stubs on PATH that record their calls.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/pandoc/fixtures.sh"
  import "$SHELLOPS_DIR/lib/tectonic/fixtures.sh"

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/render"

  export PATH="$TEST_DIR/fixtures/tectonic/bin:$TEST_DIR/fixtures/pandoc/bin:$PATH"
  export TOOL_STUB_LOG="$BATS_TEST_TMPDIR/stubs.log"
  export TECTONIC_HOME="$BATS_TEST_TMPDIR/tools/tectonic"

  SRC="$BATS_TEST_TMPDIR/src"
  MD="$(pandoc__fixture_markdown "$SRC")"
  TEX="$(tectonic__fixture_source "$SRC")"
  TEMPLATE="$(pandoc__fixture_template "$BATS_TEST_TMPDIR/templates")"
  OUT="$BATS_TEST_TMPDIR/dist"
}

@test "collect_sources: a directory contributes its .tex and .md files in name order and nothing else" {
  touch "$SRC/notes.txt"
  @arr list "$SRC"
  run collect_sources "$list"
  assert_success
  assert_struct "[\"$MD\",\"$TEX\"]"
}

@test "collect_sources: a file is taken as it is and paths accumulate in order" {
  @arr value "$TEX" "$MD"
  run collect_sources "$value"
  assert_success
  assert_struct "[\"$TEX\",\"$MD\"]"
}

@test "collect_sources: a path that is neither a file nor a directory fails" {
  @arr value "$SRC/missing.tex"
  run collect_sources "$value"
  assert_failure
  assert_output --partial "source not found"
}

@test "render_source: a file that is neither .tex nor .md fails" {
  touch "$SRC/notes.txt"
  run render_source "$SRC/notes.txt" "" "$OUT"
  assert_failure
  assert_output --partial "not a .tex or .md source"
}

@test "render_all: renders every source, markdown through pandoc and the template, and writes a valid artifacts.json" {
  @arr list "$SRC"
  run --separate-stderr render_all "$OUT" "$TEMPLATE" "$(collect_sources "$list")"
  assert_success
  assert_equal "$(json_of "$output")" "[\"$OUT/one-pager.pdf\",\"$OUT/report.pdf\"]"
  [ -f "$OUT/one-pager.pdf" ]
  [ -f "$OUT/report.pdf" ]
  [ -f "$OUT/.tex/one-pager.tex" ]
  assert_equal "$(json_of "$(cat "$OUT/artifacts.json")")" "[\"$OUT/one-pager.pdf\",\"$OUT/report.pdf\"]"
  tarball__validate_artifacts "$(cat "$OUT/artifacts.json")"
  grep -q -- "--template $TEMPLATE" "$TOOL_STUB_LOG"
}

@test "render_all: an empty source list fails before touching the outdir" {
  @arr empty
  run render_all "$OUT" "" "$empty"
  assert_failure
  assert_output --partial "no sources to render"
  [ ! -d "$OUT" ]
}

@test "render: a source directory renders every document into the outdir and writes artifacts.json" {
  run main --template "$TEMPLATE" --outdir "$OUT" "$SRC"
  assert_success
  [ -f "$OUT/one-pager.pdf" ]
  [ -f "$OUT/report.pdf" ]
  assert_equal "$(json_of "$(cat "$OUT/artifacts.json")")" "[\"$OUT/one-pager.pdf\",\"$OUT/report.pdf\"]"
}

@test "render: sources repeat, and a single file renders alone" {
  run main --outdir "$OUT" "$TEX"
  assert_success
  assert_equal "$(json_of "$(cat "$OUT/artifacts.json")")" "[\"$OUT/report.pdf\"]"
}

@test "render: without a source it prints the usage and fails" {
  run main --outdir "$OUT"
  assert_failure
  assert_output --partial "a source is required"
}

@test "render: an unknown option prints the usage and fails" {
  run main --bogus "$SRC"
  assert_failure
  assert_output --partial "Unknown option: --bogus"
}

@test "render: --outdir defaults to ./dist" {
  cd "$BATS_TEST_TMPDIR"
  run main "$TEX"
  assert_success
  [ -f "$BATS_TEST_TMPDIR/dist/artifacts.json" ]
}
