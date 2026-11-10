#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  PROFILE="$SHELLOPS_DIR/cli/profile"
}

@test "profile: runs the named profiler, prints its report and passes the command's status through" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  run "$PROFILE" forks sh -c 'true | true; exit 2'
  assert_failure 2
  assert_line --index 3 " sh                                 1      100.0%"
  assert_line --index 5 " Programs started                   1"
}

@test "profile: drops the command's stdout so the report stands alone" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  run "$PROFILE" forks sh -c 'echo noise'
  assert_success
  refute_output --partial noise
}

@test "profile: --list names every profiler with what it measures" {
  run "$PROFILE" --list
  assert_success
  assert_line --regexp '^forks +Measures how many subprocesses'
}

@test "profile: refuses with usage when no profiler is named" {
  run "$PROFILE"
  assert_failure
  assert_output --partial "no profiler named"
  assert_output --partial "Usage: ops profile"
}

@test "profile: refuses an unknown profiler and names the known ones" {
  run "$PROFILE" bogus true
  assert_failure
  assert_output --partial "Unknown profile: bogus"
  assert_output --partial "Expected one of: forks"
}

@test "profile: refuses with usage when no command is given" {
  run "$PROFILE" forks
  assert_failure
  assert_output --partial "no command given"
}

: <<'DOC'
Builds and prints a PATH directory holding every program the CLI reaches for
before it checks the profiler's needs, and nothing else, so strace is the one
thing missing from it.
DOC
path_without_strace() {
  __path_without_strace__bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$__path_without_strace__bin"
  for __path_without_strace__tool in bash dirname cat uname tput awk sed grep sort find mktemp rm tr; do
    if __path_without_strace__real="$(command -v "$__path_without_strace__tool")"; then
      ln -s "$__path_without_strace__real" "$__path_without_strace__bin/$__path_without_strace__tool"
    fi
  done
  printf '%s\n' "$__path_without_strace__bin"
}

@test "profile: says what to install when a profiler's needs are missing" {
  PATH="$(path_without_strace)" run "$PROFILE" forks true
  assert_failure
  assert_output --partial "forks needs strace; install with ops install strace"
}

@test "profile: --help prints usage" {
  run "$PROFILE" --help
  assert_success
  assert_output --partial "Usage: ops profile"
}
