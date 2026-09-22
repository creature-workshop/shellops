#!/usr/bin/env bats
# Covers lib/pandoc: turning a markdown document into LaTeX through a
# template. pandoc is a stub on PATH that records its calls.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/pandoc/api.sh"
  import "$SHELLOPS_DIR/lib/pandoc/fixtures.sh"

  export PATH="$TEST_DIR/fixtures/pandoc/bin:$PATH"
  export TOOL_STUB_LOG="$BATS_TEST_TMPDIR/stubs.log"

  MD="$(pandoc__fixture_markdown "$BATS_TEST_TMPDIR/src")"
  TEMPLATE="$(pandoc__fixture_template "$BATS_TEST_TMPDIR/templates")"
  OUT="$BATS_TEST_TMPDIR/dist/.tex"
}

@test "pandoc__markdown_to_tex: renders through the template into the directory and prints the .tex path" {
  run --separate-stderr pandoc__markdown_to_tex "$MD" "$TEMPLATE" "$OUT"
  assert_success
  assert_output "$OUT/one-pager.tex"
  grep -q "through $TEMPLATE" "$OUT/one-pager.tex"
  grep -q -- "--template $TEMPLATE" "$TOOL_STUB_LOG"
}

@test "pandoc__markdown_to_tex: without a template, pandoc's own standalone template is used" {
  run --separate-stderr pandoc__markdown_to_tex "$MD" "" "$OUT"
  assert_success
  assert_output "$OUT/one-pager.tex"
  grep -q "through default" "$OUT/one-pager.tex"
  run ! grep -q -- "--template" "$TOOL_STUB_LOG"
}
