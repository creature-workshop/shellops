#!/usr/bin/env bats
# Covers lib/poppler: rendering the pages of a PDF as PNGs. pdftoppm is a
# stub on PATH that records its calls.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/poppler/api.sh"

  export PATH="$TEST_DIR/fixtures/poppler/bin:$PATH"
  export TOOL_STUB_LOG="$BATS_TEST_TMPDIR/stubs.log"

  PDF="$BATS_TEST_TMPDIR/report.pdf"
  printf '%%PDF-stub\n' > "$PDF"
  STEM="$BATS_TEST_TMPDIR/snapshots/report/page"
}

@test "poppler__render_pages: renders the pages as PNGs at the stem, at 110 dpi" {
  run poppler__render_pages "$PDF" "$STEM"
  assert_success
  [ -f "$STEM-1.png" ]
  grep -q "pdftoppm -r 110 -png $PDF $STEM" "$TOOL_STUB_LOG"
}

@test "poppler__render_pages: removes the pages rendered at the stem before" {
  mkdir -p "$BATS_TEST_TMPDIR/snapshots/report"
  touch "$STEM-7.png"
  run poppler__render_pages "$PDF" "$STEM"
  assert_success
  [ ! -e "$STEM-7.png" ]
}

@test "poppler__render_pages: the dpi option sets the resolution" {
  @obj options '.dpi' 200
  run poppler__render_pages "$PDF" "$STEM" "$options"
  assert_success
  grep -q "pdftoppm -r 200 -png $PDF $STEM" "$TOOL_STUB_LOG"
}
