#!/usr/bin/env bats
# Covers `action browser frame`'s own decisions: how the flags become the
# options struct, and which structs it refuses before the driver launches
# anything. The driver's run is covered in test/chromedriver.frame.bats.
#
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  unset BROWSER_CHROME

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/browser/frame"
  __frame__OPTIONS="$(default_options)"
}

field() {
  @get "$__frame__OPTIONS" "$1"
}

problems() {
  option_problems "$__frame__OPTIONS"
}

@test "default_options: a viewport, seconds, and no page" {
  assert_equal "$(field '.url')" ""
  assert_equal "$(field '.width')" 2560
  assert_equal "$(field '.height')" 1440
  assert_equal "$(field '.settle')" 1.5
  assert_equal "$(field '.rate')" 0
  assert_equal "$(field '.ready_in')" body
  assert_equal "$(field '.prefix')" frame
  assert_equal "$(field '.allow_software')" false
  assert_equal "$(@len "$(field '.at')")" 0
}

@test "default_options: Chrome comes from the lib's default" {
  export BROWSER_CHROME=/opt/chrome/chrome
  __frame__OPTIONS="$(default_options)"

  assert_equal "$(field '.chrome')" /opt/chrome/chrome
}

@test "parse_args: a valued flag lands on the field of its name" {
  parse_args --url http://localhost:3000/ --ready-in pre --hide pre --out-dir shots

  assert_equal "$(field '.url')" "http://localhost:3000/"
  assert_equal "$(field '.ready_in')" pre
  assert_equal "$(field '.hide')" pre
  assert_equal "$(field '.out_dir')" shots
}

@test "parse_args: --at splits on commas into the states" {
  parse_args --at 0.5,0.9,1

  assert_equal "$(@len "$(field '.at')")" 3
  assert_equal "$(@join "$(field '.at')" " ")" "0.5 0.9 1"
}

@test "default_options: the ANGLE backend is vulkan" {
  assert_equal "$(field '.angle')" vulkan
}

@test "parse_args: --allow-software is a switch" {
  parse_args --allow-software

  assert_equal "$(field '.allow_software')" true
}

@test "parse_args: a regex reaches the options as written" {
  parse_args --ready 'lut (\d+)/\1(?!\d)'

  assert_equal "$(field '.ready')" 'lut (\d+)/\1(?!\d)'
}

@test "parse_args: a flag standing last is refused with the usage" {
  run parse_args --url
  assert_failure
  assert_output --partial "Missing value for --url"
  assert_output --partial "Usage: action browser frame"
}

@test "parse_args: an unknown option is refused" {
  run parse_args --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
}

@test "parse_args: a bare word is refused" {
  run parse_args shots
  assert_failure
  assert_output --partial "Unexpected argument: shots"
}

@test "script_source: a file name reads the file" {
  printf 'at => window.scrollTo(0, at)\n' > "$BATS_TEST_TMPDIR/scroll.js"

  run script_source "$BATS_TEST_TMPDIR/scroll.js"
  assert_success
  assert_output 'at => window.scrollTo(0, at)'
}

@test "script_source: anything else is the source itself" {
  run script_source 'at => at'
  assert_success
  assert_output 'at => at'
}

@test "resolve_scripts: --state and --count may name files" {
  printf 'at => at\n' > "$BATS_TEST_TMPDIR/state.js"
  parse_args --state "$BATS_TEST_TMPDIR/state.js" --count 'tick => tick()'

  resolved="$(resolve_scripts "$__frame__OPTIONS")"
  assert_equal "$(@get "$resolved" '.state')" 'at => at'
  assert_equal "$(@get "$resolved" '.count')" 'tick => tick()'
}

@test "option_problems: a full set of options has none" {
  parse_args --url http://localhost:3000 --state 'at => at' --at 0.5,1 \
    --width 800 --height 600 --settle 0 --rate 3

  assert_equal "$(@len "$(problems)")" 0
}

@test "option_problems: the page as loaded needs only a URL" {
  parse_args --url https://example.test/

  assert_equal "$(@len "$(problems)")" 0
}

@test "option_problems: --url is required" {
  run problems
  assert_output --partial "--url is required"
}

@test "option_problems: --url must be http(s)" {
  parse_args --url localhost:3000

  run problems
  assert_output --partial "--url is required"
}

@test "option_problems: a state without --at is refused" {
  parse_args --url http://localhost:3000 --state 'at => at'

  run problems
  assert_output --partial "--state and --at go together"
}

@test "option_problems: --at without a state is refused" {
  parse_args --url http://localhost:3000 --at 0.5

  run problems
  assert_output --partial "--state and --at go together"
}

@test "option_problems: a viewport is whole pixels above zero" {
  parse_args --url http://localhost:3000 --width 0
  run problems
  assert_output --partial "--width and --height"

  __frame__OPTIONS="$(default_options)"
  parse_args --url http://localhost:3000 --height 12.5
  run problems
  assert_output --partial "--width and --height"
}

@test "option_problems: a wait is a number of seconds, zero or more" {
  parse_args --url http://localhost:3000 --settle -1
  run problems
  assert_output --partial "--settle, --rate"

  __frame__OPTIONS="$(default_options)"
  parse_args --url http://localhost:3000 --ready-seconds soon
  run problems
  assert_output --partial "--ready-seconds"
}

@test "option_problems: every problem is named, not only the first" {
  parse_args --state 'at => at' --width 0

  assert_equal "$(@len "$(problems)")" 3
  run problems
  assert_output --partial "--url is required"
  assert_output --partial "--state and --at"
  assert_output --partial "--width and --height"
}

@test "fields_pass: true only when every named field passes the predicate" {
  parse_args --width 800 --height 0

  assert_equal "$(fields_pass "$__frame__OPTIONS" is_positive_integer .width)" true
  assert_equal "$(fields_pass "$__frame__OPTIONS" is_positive_integer .width .height)" false
}

@test "is_url: http and https with a host" {
  assert_equal "$(is_url http://localhost:3000)" true
  assert_equal "$(is_url https://example.test/page?debug)" true
  assert_equal "$(is_url localhost:3000)" false
  assert_equal "$(is_url http://)" false
  assert_equal "$(is_url "")" false
}

@test "is_positive_integer: whole numbers above zero" {
  assert_equal "$(is_positive_integer 1)" true
  assert_equal "$(is_positive_integer 2560)" true
  assert_equal "$(is_positive_integer 0)" false
  assert_equal "$(is_positive_integer 012)" false
  assert_equal "$(is_positive_integer 1.5)" false
  assert_equal "$(is_positive_integer -3)" false
  assert_equal "$(is_positive_integer "")" false
}

@test "is_seconds: a decimal, zero or more" {
  assert_equal "$(is_seconds 0)" true
  assert_equal "$(is_seconds 1.5)" true
  assert_equal "$(is_seconds 180)" true
  assert_equal "$(is_seconds -1)" false
  assert_equal "$(is_seconds 1.)" false
  assert_equal "$(is_seconds .5)" false
  assert_equal "$(is_seconds 1.2.3)" false
  assert_equal "$(is_seconds soon)" false
  assert_equal "$(is_seconds "")" false
}

@test "main: refused options never reach the driver, and every problem is named" {
  chromedriver__frame() { echo "ran chromedriver__frame"; }

  run main --url localhost --width 0
  assert_failure
  assert_output --partial "--url is required"
  assert_output --partial "--width and --height"
  refute_output --partial "ran chromedriver__frame"
}

@test "main: sound options reach the driver with their scripts resolved" {
  chromedriver__frame() { echo "$1"; }
  printf 'at => window.scrollTo(0, at)\n' > "$BATS_TEST_TMPDIR/state.js"

  run main --url http://localhost:3000 --state "$BATS_TEST_TMPDIR/state.js" --at 0.5 --allow-software
  assert_success
  assert_equal "$(@get "$output" '.state')" 'at => window.scrollTo(0, at)'
  assert_equal "$(@join "$(@get "$output" '.at')" ",")" "0.5"
  assert_equal "$(@get "$output" '.allow_software')" true
  assert_equal "$(@get "$output" '.url')" "http://localhost:3000"
}
