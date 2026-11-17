#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/profile/api.sh"
}

@test "profile__names: every profiler plugin under lib, in sorted path order" {
  run profile__names
  assert_success
  @len count "$output"
  assert_equal "$count" "$(find "$SHELLOPS_DIR/lib" -name '*.profile.op.sh' | wc -l)"
  @get first "$output" '.[0]'
  assert_equal "$first" forks
}

@test "every profiler answers each required method" {
  __missing=""
  @join joined "$(profile__names)" ' '
  for __name in $joined; do
    for __method in summary run report totals; do
      command -v "$(kinds__fn "$__name" "$__method")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__method"
    done
  done
  assert_equal "$__missing" ""
}

@test "profile__load_profilers: a plugin under a root with a space in its path loads" {
  __root="$BATS_TEST_TMPDIR/has space/lib"
  mkdir -p "$__root"
  cp "$TEST_DIR/fixtures/profile/demo.profile.op.sh" "$__root/"

  profile__load_profilers "$BATS_TEST_TMPDIR/has space"
  run kinds__registered profile demo
  assert_output true
}

@test "profile__summary: what a profiler measures, in one line" {
  run profile__summary forks
  assert_output "Measures how many subprocesses a command spawns."
}

@test "forks declares strace as its need, and the kind holds it to that" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  run kinds__assert_needs profile forks
  assert_success
  assert_equal "$(json_of "$(forks_needs)")" '["strace"]'
}

@test "profile__run / profile__report: the methods run by name" {
  cp "$TEST_DIR/fixtures/profile/demo.profile.op.sh" "$BATS_TEST_TMPDIR/"
  profile__load_profilers "$BATS_TEST_TMPDIR"

  trace="$BATS_TEST_TMPDIR/trace"
  run profile__run demo "$trace" true
  assert_success
  run profile__report demo "$trace"
  assert_output "ran"
}

@test "profile__totals: the measures a recording comes to, as integers by measure" {
  cp "$TEST_DIR/fixtures/profile/demo.profile.op.sh" "$BATS_TEST_TMPDIR/"
  profile__load_profilers "$BATS_TEST_TMPDIR"

  run profile__totals demo "$BATS_TEST_TMPDIR/trace"
  assert_success
  @get ran "$output" '.ran'
  assert_equal "$ran" 1
}

@test "forks' totals are its forks and starts" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  trace="$BATS_TEST_TMPDIR/trace"
  profile__run forks "$trace" sh -c 'true | true'
  run profile__totals forks "$trace"
  assert_success
  @keys keys "$output"
  assert_equal "$(json_of "$keys")" '["forks","starts"]'
}

@test "profile__describe: one line per profiler, name then summary" {
  run profile__describe
  assert_line --regexp '^forks +Measures how many subprocesses a command spawns\.$'
}
