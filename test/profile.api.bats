#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/profile/api.sh"
}

@test "profile_names: every profiler plugin under lib, in sorted path order" {
  run profile_names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/lib" -name '*.profile.op.sh' | wc -l)"
  assert_equal "$(@get "$output" '.[0]')" forks
}

@test "every profiler answers each required role" {
  __missing=""
  for __name in $(@join "$(profile_names)" ' '); do
    for __role in summary run report; do
      command -v "$(kinds_fn "$__name" "$__role")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__role"
    done
  done
  assert_equal "$__missing" ""
}

@test "profile_load_profilers: a plugin under a root with a space in its path loads" {
  __root="$BATS_TEST_TMPDIR/has space/lib"
  mkdir -p "$__root"
  cp "$TEST_DIR/fixtures/profile/demo.profile.op.sh" "$__root/"

  profile_load_profilers "$BATS_TEST_TMPDIR/has space"
  run kinds_registered profile demo
  assert_output true
}

@test "profile_summary: what a profiler measures, in one line" {
  run profile_summary forks
  assert_output "Measures how many subprocesses a command spawns."
}

@test "profile_missing_needs: the needs off the PATH, empty when all are present" {
  @profile.needy() {
    @summary() { :; }
    @needs() { @arr sh no-such-program-here; }
    @run() { :; }
    @report() { :; }
  }
  profile_load needy

  run profile_missing_needs needy
  assert_output '["no-such-program-here"]'

  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  run profile_missing_needs forks
  assert_output '[]'
}

@test "profile_run / profile_report: the roles run by name" {
  cp "$TEST_DIR/fixtures/profile/demo.profile.op.sh" "$BATS_TEST_TMPDIR/"
  profile_load_profilers "$BATS_TEST_TMPDIR"

  trace="$BATS_TEST_TMPDIR/trace"
  run profile_run demo "$trace" true
  assert_success
  run profile_report demo "$trace"
  assert_output "ran"
}

@test "profile_describe: one line per profiler, name then summary" {
  run profile_describe
  assert_line --regexp '^forks +Measures how many subprocesses a command spawns\.$'
}
