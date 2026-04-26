#!/usr/bin/env bats

# renderer.bats — tests for opx_error.lib.sh (shellops POSIX error renderer)
#
# Run:  bats engine/errors/tests/renderer.bats

RENDERER_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

setup() {
  export __OPS_ERROR_CATALOG="$RENDERER_DIR/error_catalog.en.txt"
  unset __OPS_TIER
  unset NO_COLOR FORCE_COLOR OPS_COLOR OPS_DIAGNOSTIC_FORMAT CI COLORTERM
  export TERM=dumb
  . "$RENDERER_DIR/opx_error.lib.sh"
}

# Double-quoted -c: \$ escapes are for the *parent* shell; child sh still sees
# . "$1" && shift && opx_render_error "$@"  (avoids shellcheck SC2016 on single-quoted -c)
render() {
  env -u NO_COLOR -u FORCE_COLOR -u CI -u COLORTERM \
    TERM=dumb \
    __OPS_ERROR_CATALOG="$__OPS_ERROR_CATALOG" \
    sh -c ". \"\$1\" && shift && opx_render_error \"\$@\"" \
    -- "$RENDERER_DIR/opx_error.lib.sh" "$@" 2>&1
}

render_color() {
  env -u NO_COLOR -u CI -u COLORTERM \
    FORCE_COLOR=1 TERM=xterm-256color \
    __OPS_ERROR_CATALOG="$__OPS_ERROR_CATALOG" \
    sh -c ". \"\$1\" && shift && opx_render_error \"\$@\"" \
    -- "$RENDERER_DIR/opx_error.lib.sh" "$@" 2>&1
}

# ---------------------------------------------------------------------------
# Color detection
# ---------------------------------------------------------------------------

@test "color: NO_COLOR forces none" {
  NO_COLOR=1 __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "none" ]
}

@test "color: OPS_COLOR=never forces none" {
  OPS_COLOR=never __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "none" ]
}

@test "color: OPS_DIAGNOSTIC_FORMAT=plain forces none" {
  OPS_DIAGNOSTIC_FORMAT=plain __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "none" ]
}

@test "color: FORCE_COLOR forces truecolor" {
  FORCE_COLOR=1 __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "truecolor" ]
}

@test "color: OPS_COLOR=always forces truecolor" {
  OPS_COLOR=always __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "truecolor" ]
}

@test "color: TERM=dumb forces none" {
  TERM=dumb __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "none" ]
}

@test "color: CI forces none" {
  CI=true __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "none" ]
}

@test "color: CI + FORCE_COLOR → FORCE_COLOR wins" {
  FORCE_COLOR=1 CI=true __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "truecolor" ]
}

@test "color: NO_COLOR + FORCE_COLOR → NO_COLOR wins" {
  NO_COLOR=1 FORCE_COLOR=1 __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "none" ]
}

@test "color: non-tty without overrides → none" {
  TERM=xterm-256color __OPS_TIER="" run __opx_error__color_mode
  [ "$output" = "none" ]
}

# ---------------------------------------------------------------------------
# Catalog lookup
# ---------------------------------------------------------------------------

@test "catalog: looks up known key" {
  run __opx_error__cat_get "catalog.E003.key"
  [ "$output" = "unexpected-token" ]
}

@test "catalog: looks up known help" {
  run __opx_error__cat_get "catalog.E003.help"
  [[ "$output" == *"Check braces"* ]]
}

@test "catalog: returns empty for unknown key" {
  run __opx_error__cat_get "catalog.ZZZZ.key"
  [ "$output" = "" ]
}

@test "catalog: inline catalog works" {
  unset __OPS_ERROR_CATALOG
  __OPS_ERROR_CATALOG_INLINE="test.key = hello-world"
  run __opx_error__cat_get "test.key"
  [ "$output" = "hello-world" ]
}

# ---------------------------------------------------------------------------
# Header rendering
# ---------------------------------------------------------------------------

@test "header: shows severity, key, and code" {
  result=$(render --code E003 --severity error --message "bad token")
  [[ "$result" == *"error"* ]]
  [[ "$result" == *"unexpected-token"* ]]
  [[ "$result" == *"E003"* ]]
}

@test "header: unknown code shows 'unknown' key" {
  result=$(render --code ZZZZ --severity error --message "mystery")
  [[ "$result" == *"unknown"* ]]
  [[ "$result" == *"ZZZZ"* ]]
}

@test "header: warn severity" {
  result=$(render --code E003 --severity warn --message "heads up")
  [[ "$result" == *"warn"* ]]
}

# ---------------------------------------------------------------------------
# Location
# ---------------------------------------------------------------------------

@test "location: shows file, line, column" {
  result=$(render --code E003 --severity error --message "oops" \
    --file "deploy.ops" --line 10 --col 5)
  [[ "$result" == *"at deploy.ops:10:5:"* ]]
}

@test "location: omitted when no file" {
  result=$(render --code E003 --severity error --message "oops")
  [[ "$result" != *"at "* ]]
}

# ---------------------------------------------------------------------------
# Source snippet
# ---------------------------------------------------------------------------

@test "snippet: shows error line with annotation" {
  result=$(render --code E003 --severity error --message "bad" \
    --file "t.ops" --line 5 --col 3 --end-col 4 \
    --source "  } extra")
  [[ "$result" == *"5 |"* ]]
  [[ "$result" == *"} extra"* ]]
  [[ "$result" == *"<--- The issue is"* ]]
}

@test "snippet: shows context before" {
  result=$(render --code E003 --severity error --message "bad" \
    --file "t.ops" --line 5 --col 3 --end-col 4 \
    --source "  } extra" \
    --context-before '  run "deploy"')
  [[ "$result" == *"4 |"* ]]
  [[ "$result" == *'run "deploy"'* ]]
}

@test "snippet: shows context after" {
  result=$(render --code E003 --severity error --message "bad" \
    --file "t.ops" --line 5 --col 3 --end-col 4 \
    --source "  } extra" \
    --context-after "@done")
  [[ "$result" == *"6 |"* ]]
  [[ "$result" == *"@done"* ]]
}

@test "snippet: dot markers appear below span" {
  result=$(render --code E003 --severity error --message "bad" \
    --file "t.ops" --line 2 --col 6 --end-col 17 \
    --source "@use ./validaton as validate")
  [[ "$result" == *"˙˙˙˙˙˙˙˙˙˙˙"* ]]
}

@test "snippet: span at column 1 has no prefix" {
  result=$(render --code E00D --severity error --message "unclosed" \
    --file "t.ops" --line 3 --col 1 --end-col 5 \
    --source "test content")
  [[ "$result" == *"3 |"* ]]
  [[ "$result" == *"<--- The issue is"* ]]
}

# ---------------------------------------------------------------------------
# Message and hint
# ---------------------------------------------------------------------------

@test "message: displayed in output" {
  result=$(render --code E003 --severity error --message "unexpected token } at top level")
  [[ "$result" == *"unexpected token } at top level"* ]]
}

@test "hint: catalog help shown with HINT prefix" {
  result=$(render --code E003 --severity error --message "bad token")
  [[ "$result" == *"HINT:"* ]]
  [[ "$result" == *"Check braces"* ]]
}

@test "hint: ends with thumbs up emoji" {
  result=$(render --code E003 --severity error --message "bad token")
  [[ "$result" == *"👍"* ]]
}

@test "hint: no hint line for unknown code with no catalog help" {
  result=$(render --code ZZZZ --severity error --message "mystery")
  [[ "$result" != *"HINT:"* ]]
}

# ---------------------------------------------------------------------------
# All catalog error codes render correctly
# ---------------------------------------------------------------------------

@test "catalog E003: unexpected-token" {
  result=$(render --code E003 --severity error --message "test")
  [[ "$result" == *"unexpected-token"* ]]
  [[ "$result" == *"HINT:"* ]]
}

@test "catalog E00C: missing-block-open" {
  result=$(render --code E00C --severity error --message "test")
  [[ "$result" == *"missing-block-open"* ]]
}

@test "catalog E00D: unclosed-block" {
  result=$(render --code E00D --severity error --message "test")
  [[ "$result" == *"unclosed-block"* ]]
}

@test "catalog E00E: unclosed-call" {
  result=$(render --code E00E --severity error --message "test")
  [[ "$result" == *"unclosed-call"* ]]
}

@test "catalog E00F: missing-statement-break" {
  result=$(render --code E00F --severity error --message "test")
  [[ "$result" == *"missing-statement-break"* ]]
}

@test "catalog E010: expected-identifier" {
  result=$(render --code E010 --severity error --message "test")
  [[ "$result" == *"expected-identifier"* ]]
}

@test "catalog E001: invalid-error-key" {
  result=$(render --code E001 --severity error --message "test")
  [[ "$result" == *"invalid-error-key"* ]]
}

@test "catalog E002: invalid-error-code" {
  result=$(render --code E002 --severity error --message "test")
  [[ "$result" == *"invalid-error-code"* ]]
}

# ---------------------------------------------------------------------------
# ANSI color output
# ---------------------------------------------------------------------------

@test "color output: severity is red+bold" {
  result=$(render_color --code E003 --severity error --message "boom")
  [[ "$result" == *$'\033[1;31m'* ]]
}

@test "color output: annotation uses truecolor blue" {
  result=$(render_color --code E003 --severity error --message "boom" \
    --file "t.ops" --line 2 --col 1 --end-col 5 \
    --source "test line")
  [[ "$result" == *$'\033[38;2;140;170;220m'* ]]
}

@test "color output: problem token uses truecolor orange" {
  result=$(render_color --code E003 --severity error --message "boom" \
    --file "t.ops" --line 2 --col 1 --end-col 5 \
    --source "test line")
  [[ "$result" == *$'\033[1;38;2;255;102;0m'* ]]
}

@test "color output: no ANSI codes when NO_COLOR is set" {
  result=$(env NO_COLOR=1 TERM=xterm-256color \
    __OPS_ERROR_CATALOG="$__OPS_ERROR_CATALOG" \
    sh -c ". \"\$1\" && shift && opx_render_error \"\$@\"" \
    -- "$RENDERER_DIR/opx_error.lib.sh" \
    --code E003 --severity error --message "clean" 2>&1)
  [[ "$result" != *$'\033['* ]]
}

# ---------------------------------------------------------------------------
# Full integration
# ---------------------------------------------------------------------------

@test "integration: full error with source context" {
  result=$(render \
    --code E003 --severity error \
    --message "unexpected token } at top level" \
    --file "deploy.ops" --line 5 --col 3 --end-col 4 \
    --source "  } extra" \
    --context-before '  run "deploy prod"' \
    --context-after "@done")

  [[ "$result" == *"error unexpected-token (E003):"* ]]
  [[ "$result" == *"at deploy.ops:5:3:"* ]]
  [[ "$result" == *'run "deploy prod"'* ]]
  [[ "$result" == *"} extra"* ]]
  [[ "$result" == *"<--- The issue is"* ]]
  [[ "$result" == *"˙"* ]]
  [[ "$result" == *"@done"* ]]
  [[ "$result" == *"unexpected token } at top level"* ]]
  [[ "$result" == *"HINT:"* ]]
  [[ "$result" == *"👍"* ]]
}

@test "integration: minimal error — code and message only" {
  result=$(render --code E003 --severity error --message "something broke")

  [[ "$result" == *"error unexpected-token (E003):"* ]]
  [[ "$result" == *"something broke"* ]]
  [[ "$result" != *"| "* ]]
}
