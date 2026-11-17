#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"
}

teardown() {
  if [[ -n "${TEST_ROOT:-}" ]]; then
    rm -rf "$TEST_ROOT"
  fi
  return 0
}

# Creates a scoped project root and points $PROJ at it. With $1, the root sits
# at that path below the temporary directory, so a test can place the project
# under a directory of its choosing. Kept in a helper (not a @test body) to
# keep shellcheck from flagging the export/reads as lost-in-subshell.
setup_proj() {
  TEST_ROOT="$(mktemp -d)"
  TEST_PROJ="$TEST_ROOT${1:+/$1}"
  mkdir -p "$TEST_PROJ"
  export PROJ="$TEST_PROJ"
}

# Writes a one-test bats fixture at $TEST_PROJ/$1 whose test passes when $2 is
# "pass" and fails otherwise, then echoes the fixture's absolute path. Touching
# $TEST_PROJ here rather than in a @test body keeps shellcheck quiet (SC2031).
#
# The fixture is emitted with printf, not a heredoc: bats preprocesses this very
# file line by line, and a literal "@test ..." at the start of a heredoc line
# would be rewritten in place, corrupting the fixture. Keeping "@test" inside a
# printf format string (never at column zero) sidesteps that.
write_fixture() {
  local rel="$1" outcome="$2" body="false"
  [[ "$outcome" == "pass" ]] && body="true"

  mkdir -p "$TEST_PROJ/$(dirname "$rel")"
  printf '@test "%s" {\n  %s\n}\n' "$rel" "$body" > "$TEST_PROJ/$rel"
  printf '%s' "$TEST_PROJ/$rel"
}

# Writes an executable stand-in for bats at the path __testing__frameworks__bats__binary prefers, so
# a test can assert on the argv the runner builds, and the per-test timeout it
# hands bats, rather than on what bats does with them. Lives under
# test/lib/bats-*/, which run_all's find already skips.
stub_bats() {
  mkdir -p "$TEST_PROJ/test/lib/bats-core/bin"
  # shellcheck disable=SC2016  # the stub body must keep ${BATS_TEST_TIMEOUT:-} for the fake bats to expand
  printf '#!/bin/sh\nprintf "ARGV: %%s\\n" "$*"\nprintf "TIMEOUT: %%s\\n" "${BATS_TEST_TIMEOUT:-}"\n' \
    > "$TEST_PROJ/test/lib/bats-core/bin/bats"
  chmod +x "$TEST_PROJ/test/lib/bats-core/bin/bats"
}

# Writes a one-test bats fixture at $TEST_PROJ/$1 whose test sleeps for $2
# seconds and then passes, then echoes the fixture's absolute path. The
# timeout tests run it under a shorter per-test timeout.
write_slow_fixture() {
  local rel="$1" seconds="$2"

  mkdir -p "$TEST_PROJ/$(dirname "$rel")"
  printf '@test "%s" {\n  sleep %s\n}\n' "$rel" "$seconds" > "$TEST_PROJ/$rel"
  printf '%s' "$TEST_PROJ/$rel"
}


@test "register: the bats adapter self-registers on import" {
  assert_equal "$(testing__adapter_registered "bats")" true
}

@test "register: bats appears among the registered adapter ids" {
  run testing__adapter_ids
  assert_success
  assert_output --partial '"bats"'
}

@test "register: re-importing the adapter does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"

  run testing__adapter_ids
  assert_success
  assert_struct '["bats"]'
}

@test "run_selected: passes through success for a passing test file" {
  setup_proj

  run bats_run_selected "{}" "$(write_fixture pass.bats pass)"
  assert_success
  assert_output --partial "pass.bats"
}

@test "run_selected: passes through failure for a failing test file" {
  setup_proj

  run bats_run_selected "{}" "$(write_fixture fail.bats fail)"
  assert_failure
}

@test "run_selected: runs only the files it is given" {
  setup_proj
  local selected
  selected="$(write_fixture selected.bats pass)"
  write_fixture other.bats fail >/dev/null

  run bats_run_selected "{}" "$selected"
  assert_success
  assert_output --partial "selected.bats"
  refute_output --partial "other.bats"
}

@test "run_selected: fails when no test files are given" {
  run bats_run_selected "{}"
  assert_failure
  assert_output --partial "no test files"
}

@test "run_all: runs every .bats file under \$PROJ/test" {
  setup_proj
  write_fixture test/one.bats pass >/dev/null
  write_fixture test/two.bats pass >/dev/null

  run bats_run_all
  assert_success
  assert_output --partial "test/one.bats"
  assert_output --partial "test/two.bats"
}

@test "run_all: skips vendored test/lib bats files" {
  setup_proj
  write_fixture test/real.bats pass >/dev/null
  write_fixture test/lib/bats-core/vendored.bats fail >/dev/null

  run bats_run_all
  assert_success
  assert_output --partial "test/real.bats"
  refute_output --partial "test/lib/bats-core/vendored.bats"
}

@test "run_all: runs the suite of a project below a dotted directory" {
  setup_proj .worktrees/shellops
  write_fixture test/one.bats pass >/dev/null

  run bats_run_all
  assert_success
  assert_output --partial "test/one.bats"
}

@test "run_selected: hands bats the job count the suite names" {
  setup_proj
  stub_bats

  run bats_run_selected '{"jobs":7}' one.bats
  assert_success
  assert_output --partial "--jobs 7"
}

@test "run_selected: hands bats one job when the suite names no count" {
  setup_proj
  stub_bats

  run bats_run_selected "{}" one.bats
  assert_success
  assert_output --partial "--jobs 1"
}

@test "run_selected: really runs the files at a job count above one" {
  setup_proj
  local one two
  one="$(write_fixture one.bats pass)"
  two="$(write_fixture two.bats pass)"

  run bats_run_selected '{"jobs":2}' "$one" "$two"
  assert_success
  assert_output --partial "one.bats"
  assert_output --partial "two.bats"
}

@test "run_selected: a failing file still fails at a job count above one" {
  setup_proj

  run bats_run_selected '{"jobs":2}' "$(write_fixture fail.bats fail)"
  assert_failure
}

@test "run_all: hands bats the job count the suite names" {
  setup_proj
  stub_bats
  write_fixture test/one.bats pass >/dev/null

  run bats_run_all '{"jobs":7}'
  assert_success
  assert_output --partial "--jobs 7"
}

@test "run_all: really runs the suite at a job count above one" {
  setup_proj
  write_fixture test/one.bats pass >/dev/null
  write_fixture test/two.bats pass >/dev/null

  run bats_run_all '{"jobs":2}'
  assert_success
  assert_output --partial "test/one.bats"
  assert_output --partial "test/two.bats"
}

@test "run_all: fails when there is no test directory" {
  setup_proj

  run bats_run_all
  assert_failure
  assert_output --partial "no test directory"
}

@test "run_selected: hands bats the per-test timeout the suite names, and 600 seconds when it names none" {
  setup_proj
  stub_bats

  run bats_run_selected '{"test_timeout_secs":30}' one.bats
  assert_success
  assert_output --partial "TIMEOUT: 30"

  run bats_run_selected "{}" one.bats
  assert_success
  assert_output --partial "TIMEOUT: 600"
}

@test "run_selected: a test that outruns the suite's timeout fails, naming the timeout" {
  setup_proj

  run bats_run_selected '{"test_timeout_secs":1}' "$(write_slow_fixture slow.bats 5)"
  assert_failure
  assert_output --partial "timeout after 1s"
}

@test "suite_schema: pins the runner const, allows root/glob/exclude, names no discovery of its own" {
  local frag
  frag="$(bats_suite_schema)"
  @get runner_const "$frag" '.properties.runner.const'
  assert_equal "$runner_const" "bats"
  @get additional_properties "$frag" '.additionalProperties'
  assert_equal "$additional_properties" "false"
  @get type "$frag" '.properties.root.type'
  assert_equal "$type" "string"
  # glob and exclude each accept a single pattern or an array of patterns.
  assert_equal "$(plucked "$(json_at "$frag" .properties.glob.oneOf)" .type)" '["string","array"]'
  assert_equal "$(plucked "$(json_at "$frag" .properties.exclude.oneOf)" .type)" '["string","array"]'
  # jobs is the count of tests run at once; one is the serial path.
  @get jobs_type "$frag" '.properties.jobs.type'
  assert_equal "$jobs_type" "integer"
  @get minimum "$frag" '.properties.jobs.minimum'
  assert_equal "$minimum" "1"
  # test_timeout_secs bounds one test; a hung test then fails by name.
  @get test_timeout_secs_type "$frag" '.properties.test_timeout_secs.type'
  assert_equal "$test_timeout_secs_type" "integer"
  # bats names no discovery in its bare fragment: the composer generates the
  # discovery property (default plus bats's opted-in sibling/filename) into the
  # runner's enum, so the fragment itself carries none.
  @get discovery "$frag" '.properties.discovery' 'absent'
  assert_equal "$discovery" "absent"
}

@test "suite_defaults: a bare bats suite resolves to its file/glob conventions" {
  local d
  d="$(bats_suite_defaults)"
  @get runner "$d" '.runner'
  assert_equal "$runner" "bats"
  @get root "$d" '.root'
  assert_equal "$root" "test"
  @get glob "$d" '.glob'
  assert_equal "$glob" "*.bats"
  assert_equal "$(json_at "$d" .discovery)" '["sibling","filename"]'
}

@test "strategies: bats opts into the resolver-owned sibling and filename strategies" {
  # The opt-in lives in bats_strategies, not the fragment: the composer generates
  # bats's discovery enum as "default" plus these opted-in strategies.
  assert_equal "$(json_of "$(bats_strategies)")" '["sibling","filename"]'
}
