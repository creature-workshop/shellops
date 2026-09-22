#!/usr/bin/env bats
# Covers lib/chromedriver/frame.sh: what the driver asks of a session and in
# what order, how the page's own scripts are handed to it, and what each
# deadline says when it runs out. The session is a stub that records every
# command and answers from a script the test sets; no Chrome runs.
#
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/chromedriver/api.sh"

  export CALLS="$BATS_TEST_TMPDIR/calls"
  export ANSWERS="$BATS_TEST_TMPDIR/answers"
  : > "$CALLS"
  : > "$ANSWERS"

  # The stubbed session: each command is logged as "METHOD PATH BODY" and
  # answered with the next line of $ANSWERS, or null once those run out.
  chromedriver__assert() { :; }
  chromedriver__start() { echo "start $(compact "$1")" >> "$CALLS"; @obj '.id' abc '.pid' 1 '.base' x '.log' /dev/null; }
  chromedriver__stop() { echo "stop" >> "$CALLS"; }
  chromedriver__call() {
    printf '%s %s %s\n' "$2" "$3" "$(compact "${4:-}")" >> "$CALLS"
    answer="$(sed -n 1p "$ANSWERS")"
    sed -i 1d "$ANSWERS"
    case "$answer" in
      FAIL*) error "${answer#FAIL }"; return 1 ;;
      '') printf 'null\n' ;;
      *) printf '%s\n' "$answer" ;;
    esac
  }
  sleep() { echo "sleep $1" >> "$CALLS"; }
  export -f chromedriver__assert chromedriver__start chromedriver__stop chromedriver__call sleep
}

# One line of JSON, or nothing for no body.
compact() {
  if [ -n "$1" ]; then
    printf '%s' "$1" | jq -c .
  fi
}

answers() {
  printf '%s\n' "$@" > "$ANSWERS"
}

options() {
  @obj \
    '.url' 'http://localhost:3000/?debug' \
    '.wait_for' '' \
    '.ready' '' \
    '.ready_in' 'body' \
    '.hide' '' \
    '.state' '' \
    '.at' "$(@arr)" \
    '.count' '' \
    '.rate' 0 \
    '.out_dir' "$BATS_TEST_TMPDIR/shots" \
    '.prefix' 'frame' \
    '.width' 800 \
    '.height' 600 \
    '.settle' 0.5 \
    '.ready_seconds' 60 \
    '.frame_seconds' 180 \
    '.chrome' '/opt/chrome' \
    '.angle' 'vulkan' \
    '.allow_software' "$(@false)" \
    "$@"
}

png() {
  printf 'PNG %s' "$1" | base64
}

HARDWARE='ANGLE (NVIDIA, Vulkan 1.3 (NVIDIA GeForce RTX 4090))'
SOFTWARE='ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)), SwiftShader driver)'

@test "frame: the page as loaded is one frame, and the renderer is reported" {
  answers null null "$HARDWARE" "$(png loaded)"

  run --separate-stderr chromedriver__frame "$(options)"
  assert_success
  assert_output "-  $BATS_TEST_TMPDIR/shots/frame.png"
  assert_equal "$stderr" "INFO: renderer: $HARDWARE"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/shots/frame.png")" "PNG loaded"
}

@test "frame: what a run asks of the session, in order" {
  answers null null "$HARDWARE" "$(png loaded)"

  chromedriver__frame "$(options)" >/dev/null
  run cat "$CALLS"
  assert_line --index 0 --partial "start"
  assert_line --index 0 --partial '"--use-angle=vulkan"'
  assert_line --index 0 --partial '"--window-size=800,600"'
  assert_line --index 0 --partial '"--disable-gpu-vsync"'
  assert_line --index 1 --partial 'Emulation.setDeviceMetricsOverride'
  assert_line --index 1 --partial '"width":800'
  assert_line --index 2 --partial 'POST /url {"url":"http://localhost:3000/?debug"}'
  assert_line --index 3 --partial 'POST /execute/sync'
  assert_line --index 4 'sleep 0.5'
  assert_line --index 5 --partial 'GET /screenshot'
  assert_line --index 6 'stop'
}

@test "frame: each --at value enters its state and gets its own file" {
  answers null null "$HARDWARE" null "$(png half)" null "$(png end)"

  run --separate-stderr chromedriver__frame "$(options '.state' 'at => window.scrollTo(0, at)' '.at' "$(@arr '0.5' '1')")"
  assert_success
  assert_line --index 0 "0.5  $BATS_TEST_TMPDIR/shots/frame-0_5.png"
  assert_line --index 1 "1  $BATS_TEST_TMPDIR/shots/frame-1.png"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/shots/frame-0_5.png")" "PNG half"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/shots/frame-1.png")" "PNG end"

  grep -q 'POST /execute/sync {"script":"(at => window.scrollTo(0, at))(arguments\[0\]);","args":\[0.5\]}' "$CALLS"
  grep -q '"args":\[1\]}' "$CALLS"
}

@test "frame: a rate installs the counter before the page loads and reports ticks per second" {
  answers null null null "$HARDWARE" null 28.66 "$(png loaded)"

  run --separate-stderr chromedriver__frame "$(options '.rate' 3 '.count' 'tick => setInterval(tick, 10)')"
  assert_success
  assert_output "-  $BATS_TEST_TMPDIR/shots/frame.png  28.7/s"

  run cat "$CALLS"
  assert_line --index 2 --partial 'Page.addScriptToEvaluateOnNewDocument'
  assert_line --index 2 --partial 'window.__frame_ticks = 0;'
  assert_line --index 2 --partial '(tick => setInterval(tick, 10))(() => { window.__frame_ticks += 1; });'
  assert_line --index 3 --partial 'POST /url'
  assert_line --index 6 --partial 'POST /timeouts {"script":8000}'
  assert_line --index 7 --partial 'POST /execute/async'
  assert_line --index 7 --partial '"args":[3]'
}

@test "frame: without a count, a rate counts animation frames" {
  answers null null null "$HARDWARE" null 60 "$(png loaded)"

  run chromedriver__frame "$(options '.rate' 1)"
  assert_success
  grep -q 'requestAnimationFrame(loop)' "$CALLS"
}

@test "frame: --wait-for, --ready and --hide each become one command, in that order" {
  answers null null null true "$HARDWARE" null true null "$(png loaded)"

  run chromedriver__frame "$(options '.wait_for' canvas '.ready' 'lut (\d+)/\1(?!\d)' '.ready_in' pre '.hide' pre)"
  assert_success

  run cat "$CALLS"
  assert_line --index 2 --partial 'POST /url'
  assert_line --index 3 --partial 'POST /timeouts {"script":60000}'
  assert_line --index 4 --partial 'POST /execute/async'
  assert_line --index 4 --partial '"args":["canvas"]'
  assert_line --index 5 --partial 'POST /execute/sync'
  assert_line --index 5 --partial 'webgl2'
  assert_line --index 6 --partial 'POST /timeouts {"script":60000}'
  assert_line --index 7 --partial 'POST /execute/async'
  assert_line --index 7 --partial '"args":["pre","lut (\\d+)/\\1(?!\\d)"]'
  assert_line --index 8 --partial 'POST /execute/sync'
  assert_line --index 8 --partial '"args":["pre"]'
  assert_line --index 8 --partial 'element.style.display'
}

@test "frame: a software renderer is refused before any frame" {
  answers null null "$SOFTWARE"

  run chromedriver__frame "$(options)"
  assert_failure
  assert_output --partial "software renderer (ANGLE (Google, Vulkan 1.3.0 (SwiftShader"
  assert_output --partial "--allow-software"
  refute_line --partial "GET /screenshot"
  grep -q '^stop$' "$CALLS"
}

@test "frame: --allow-software takes the frame and says what it is" {
  answers null null "$SOFTWARE" "$(png soft)"

  run chromedriver__frame "$(options '.allow_software' "$(@true)")"
  assert_success
  assert_output --partial "WARN"
  assert_output --partial "software; the picture is layout"
  assert_output --partial "-  $BATS_TEST_TMPDIR/shots/frame.png"
}

@test "frame: no WebGL2 names the backend flag" {
  answers null null null

  run chromedriver__frame "$(options)"
  assert_failure
  assert_output --partial "no WebGL2 in this Chrome; try another --angle backend"
}

@test "frame: a page that is never ready fails quoting its readout" {
  answers null null "$HARDWARE" null "FAIL script timeout" 'lut 3/8 fps 12'

  run chromedriver__frame "$(options '.ready' 'lut (\d+)/\1' '.ready_in' pre '.ready_seconds' 5)"
  assert_failure
  assert_output --partial "the page was not ready in 5s (pre: lut 3/8 fps 12)"
  assert_output --partial "--ready-seconds"
  refute_line --partial "GET /screenshot"
}

@test "frame: an element that never appears fails naming it" {
  answers null null null "FAIL script timeout"

  run chromedriver__frame "$(options '.wait_for' canvas '.ready_seconds' 5)"
  assert_failure
  assert_output --partial "no canvas on the page within 5s"
}

@test "frame: a frame that never comes back names the state and the deadline" {
  answers null null "$HARDWARE" null "FAIL chromedriver did not answer GET /screenshot in 180s"

  run chromedriver__frame "$(options '.state' 'at => at' '.at' "$(@arr '0.9')")"
  assert_failure
  assert_output --partial "no frame at 0.9 within 180s"
  assert_output --partial "--frame-seconds"
  grep -q '^stop$' "$CALLS"
}

@test "frame: the browser is stopped however the run ends" {
  answers "FAIL boom"

  run chromedriver__frame "$(options)"
  assert_failure
  grep -q '^stop$' "$CALLS"
}

@test "frame: the browser is stopped after a failed run under errexit, as an action runs" {
  answers "FAIL boom"

  run under_errexit "$(options)"
  assert_failure
  grep -q '^stop$' "$CALLS"
}

# The driver as an action runs it: under set -e, in run's own subshell.
under_errexit() {
  set -e
  chromedriver__frame "$1"
}

@test "frame: refuses to launch without chromedriver" {
  chromedriver__assert() { error "chromedriver is not installed"; return 1; }
  export -f chromedriver__assert

  run chromedriver__frame "$(options)"
  assert_failure
  assert_output --partial "chromedriver is not installed"
  refute_line --partial "start"
}

@test "frame: requires options" {
  run chromedriver__frame
  assert_failure
}

@test "count_preamble: wraps the count in a tick that bumps the counter" {
  run __chromedriver__frame__count_preamble 'tick => setInterval(tick, 10)'
  assert_success
  assert_line --index 0 'window.__frame_ticks = 0;'
  assert_line --index 1 '(tick => setInterval(tick, 10))(() => { window.__frame_ticks += 1; });'
}

@test "js_args: a number goes as a number, anything else as a string" {
  assert_equal "$(__chromedriver__frame__js_args 0.5)" '[0.5]'
  assert_equal "$(__chromedriver__frame__js_args 1)" '[1]'
  assert_equal "$(__chromedriver__frame__js_args intro)" '["intro"]'
  assert_equal "$(__chromedriver__frame__js_args 1.2.3)" '["1.2.3"]'
}

@test "file: the prefix, then the state with dots turned to underscores" {
  opts="$(@obj '.out_dir' shots '.prefix' frame)"

  assert_equal "$(__chromedriver__frame__file "$opts" 0.9)" shots/frame-0_9.png
  assert_equal "$(__chromedriver__frame__file "$opts" 'act two')" shots/frame-act_two.png
  assert_equal "$(__chromedriver__frame__file "$opts" '')" shots/frame.png
}

@test "report: the state, the file, and the rate when there is one" {
  assert_equal "$(__chromedriver__frame__report 0.9 shots/frame-0_9.png 28.3)" "0.9  shots/frame-0_9.png  28.3/s"
  assert_equal "$(__chromedriver__frame__report '' shots/frame.png '')" "-  shots/frame.png"
}

@test "is_software: names the software rasterizers" {
  assert_equal "$(__chromedriver__frame__is_software "SwiftShader Device (Subzero)")" true
  assert_equal "$(__chromedriver__frame__is_software "Mesa llvmpipe (LLVM 15.0.7, 256 bits)")" true
  assert_equal "$(__chromedriver__frame__is_software "ANGLE (Intel, Vulkan 1.4.318 (Intel(R) Graphics (LNL)))")" false
}

@test "grace: five seconds past the count" {
  assert_equal "$(__chromedriver__frame__grace 3)" 8
  assert_equal "$(__chromedriver__frame__grace 1.5)" 6.5
}

@test "wants_rate: only a rate above zero counts" {
  assert_equal "$(__chromedriver__frame__wants_rate "$(@obj '.rate' 0)")" false
  assert_equal "$(__chromedriver__frame__wants_rate "$(@obj '.rate' 1.5)")" true
}
