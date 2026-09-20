#!/usr/bin/env bats

# The trace line reader (lib/testing/trace/lines.awk): what one line of an
# strace -f trace is, read through a driver that prints every whole call's
# fields, over the fixture trace beside the library.

setup() {
  load helpers/setup.bash
  TRACE="$SHELLOPS_DIR/lib/testing/trace/trace.fixture.txt"
}

# The driver's lines: pid, syscall, path, result, failed, missing, child.
calls() {
  awk \
    -f "$SHELLOPS_DIR/lib/testing/trace/lines.awk" \
    -f "$TEST_DIR/fixtures/trace/lines.awk" \
    "$TRACE"
}

# The driver's line for the first call of <syscall> whose path is <path>.
call_of() {
  calls | awk -F'\t' -v s="$1" -v p="$2" '$2 == s && $3 == p { print; exit }'
}

@test "lines: a call written in one piece reads as pid, syscall, path and result" {
  run call_of openat /proj/lib/a.sh
  assert_output "$(printf '1000\topenat\t/proj/lib/a.sh\t3\t0\t0\t')"
}

@test "lines: a call another process interrupted is read once, whole, from its two halves" {
  # pid 1001's openat of d.sh was cut by pid 1000's open of /etc/passwd.
  run call_of openat d.sh
  assert_output "$(printf '1001\topenat\td.sh\t3\t0\t0\t')"
  assert_equal "$(calls | grep -c "$(printf '\topenat\td.sh\t')")" 1
}

@test "lines: a result that names an error reads as failed, and ENOENT as missing" {
  run call_of newfstatat lib/missing.sh
  assert_output "$(printf '1000\tnewfstatat\tlib/missing.sh\t-1 ENOENT (No such file or directory)\t1\t1\t')"

  run call_of readlink /proj/lib/a.sh
  assert_output "$(printf '1000\treadlink\t/proj/lib/a.sh\t-1 EINVAL (Invalid argument)\t1\t0\t')"
}

@test "lines: a path relative to a descriptor other than AT_FDCWD is no path the trace can place" {
  run call_of openat ""
  assert_line --partial "$(printf '1000\topenat\t\t7')"
}

@test "lines: a clone's result is the child it started" {
  run calls
  assert_line "$(printf '1000\tclone\t\t1001\t0\t0\t1001')"
}

@test "lines: an execve names the program's path, and a failed one is failed" {
  run call_of execve /usr/local/sbin/bash
  assert_output --partial "$(printf '\t1\t1\t')"
  run call_of execve /proj/bin/tool
  assert_output "$(printf '1000\texecve\t/proj/bin/tool\t0\t0\t0\t')"
}

@test "lines: a line that is not a call is passed over" {
  run calls
  refute_line --partial "exited"
  refute_line --partial "unfinished"
}
