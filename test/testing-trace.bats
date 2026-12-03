#!/usr/bin/env bats

# The facts a trace holds (lib/testing/trace/reads.awk, read through
# __testing__trace__facts): the files it read and probed for, the programs it
# started and the addresses it reached for, over the fixture trace of a
# repository at /proj beside the library; the facts shaped into the one
# struct a test's observation is (observation.awk); and a command recorded
# under the tracer and read back, which skips where the host cannot trace.

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import \
    "$SHELLOPS_DIR/lib/git/api.sh" \
    "$SHELLOPS_DIR/lib/testing/trace/api.sh"

  # The tracer loads the command kind when it first traces. The cases that
  # empty the PATH need it loaded before they do.
  __testing__trace__load_commands

  FIXTURES="$SHELLOPS_DIR/lib/testing/trace"
}

teardown() {
  rm -rf "${TEST_PROJ:-}"
  return 0
}

# The fixture trace's facts, as __testing__trace__facts reads them.
fixture_facts() {
  __testing__trace__facts \
    "$FIXTURES/trace.fixture.txt" \
    /proj \
    /proj \
    "$FIXTURES/tracked.fixture.txt"
}

# The field at <path> of the last run's output, on one line.
field() {
  @get __field__value "$output" "$1"
  @compact __field__out "$__field__value"
  println "$__field__out"
}

@test "facts: every tracked file the trace read, once each, sorted" {
  run fixture_facts
  assert_success
  assert_line "$(printf 'read\t.envrc')"
  assert_line "$(printf 'read\tbin/tool')"
  assert_line "$(printf 'read\tlib/a.sh')"
  assert_line "$(printf 'read\tlib/b/c.sh')"
  assert_line "$(printf 'read\tlib/e.sh')"
  assert_line "$(printf 'read\ttest/x.bats')"
  assert_equal "$(fixture_facts | grep -c "$(printf 'read\tlib/a.sh')")" 1
}

@test "facts: a relative path is placed by its process's working directory, and a child starts where its parent was" {
  # pid 1001 was cloned from 1000 at /proj, moved to lib/b, and opened ../a.sh
  # and d.sh from there.
  run fixture_facts
  assert_line "$(printf 'read\tlib/b/d.sh')"
  refute_line --partial "b/lib/a.sh"
}

@test "facts: a chdir that failed moves nothing" {
  # pid 1000's chdir to /nowhere failed; its next open of lib/e.sh still
  # resolves under /proj.
  run fixture_facts
  assert_line "$(printf 'read\tlib/e.sh')"
}

@test "facts: an interrupted call is read once its second half arrives" {
  # pid 1001's openat of d.sh was cut by pid 1000's open of /etc/passwd.
  run fixture_facts
  assert_line "$(printf 'read\tlib/b/d.sh')"
  refute_line --partial "passwd"
}

@test "facts: a probe is a repository path asked for and not found, tracked or not" {
  run fixture_facts
  assert_line "$(printf 'probe\tlib/missing.sh')"
}

@test "facts: a read outside the repository, off the tracked list, or relative to a descriptor is dropped" {
  run fixture_facts
  refute_line --partial "/etc/passwd"
  refute_line --partial "untracked.txt"
  refute_line --partial "rel.sh"
  refute_line --partial ".ops/cache"
}

@test "facts: a call that failed for any reason but ENOENT is neither a read nor a probe" {
  # readlink of lib/a.sh returned EINVAL; lib/a.sh is read by other calls, so
  # the line count for it is still one.
  assert_equal "$(fixture_facts | grep -c 'lib/a.sh')" 1
}

@test "facts: a program started is named by basename, and a failed execve started none" {
  run fixture_facts
  assert_line "$(printf 'exec\tbash')"
  assert_line "$(printf 'exec\ttool')"
  assert_equal "$(fixture_facts | grep -c "$(printf 'exec\tbash')")" 1
}

@test "facts: an internet address is a reach whether or not the connect returned; a unix socket is not" {
  run fixture_facts
  assert_line "$(printf 'connect\t93.184.216.34')"
  assert_line "$(printf 'connect\t::1')"
  refute_line --partial "nscd"
}

@test "facts: a non-call line is ignored" {
  run fixture_facts
  refute_line --partial "exited"
  refute_line --partial "wait4"
}

# The index fixture trace's facts: a git process that stats files, opens
# one, and starts a child that goes on to run bash.
index_facts() {
  __testing__trace__facts \
    "$FIXTURES/index.fixture.txt" \
    /proj \
    /proj \
    "$FIXTURES/tracked.fixture.txt"
}

@test "facts: a stat that git makes is neither a read nor a probe, in git or in a child still running git, even one written before the clone that started it returned" {
  run index_facts
  assert_success
  refute_line --partial "lib/a.sh"
  refute_line --partial "lib/missing.sh"
  refute_line --partial "rel.sh"
}

@test "facts: a file git opens is a read, and so is a file its child stats once the child runs another program" {
  run index_facts
  assert_success
  assert_line "$(printf 'read\tlib/e.sh')"
  assert_line "$(printf 'read\tlib/b/c.sh')"
}

# The hand-off fixture trace's facts for test/x.bats's runner.
runner_facts() {
  __testing__trace__facts \
    "$FIXTURES/handoff.fixture.txt" \
    /proj \
    /proj \
    "$FIXTURES/tracked.fixture.txt" \
    test/x.bats
}

@test "facts: given a test file, only its runner counts: the process that started a program naming it, and what that started after" {
  # pid 2002 started bats with test/x.bats and cloned 2004 after.
  run runner_facts
  assert_success
  assert_output "$(printf 'exec\tbats\nexec\ttool\nread\tbin/tool\nread\tlib/b/c.sh\nread\trel.sh\nread\ttest/x.bats')"
}

@test "facts: a runner's child counts from its first call, even one written before the clone that started it returned" {
  # pid 2005 read rel.sh before 2002's interrupted clone returned it.
  run runner_facts
  assert_line "$(printf 'read\trel.sh')"
}

@test "facts: the harness's config reads before the hand-off are not the runner's" {
  # pid 2000 is the traced harness, which names the file too; 2001 read
  # testmap.json; 2003 was cloned by 2002 before 2002 started bats.
  run runner_facts
  refute_line --partial "testmap.json"
  refute_line --partial "manifest.json"
  refute_line --partial "lib/a.sh"
  refute_line --partial "lib/b/d.sh"
  refute_line --partial ".envrc"
}

@test "facts: an argument that only contains the test file's path does not make a runner" {
  # pid 2001's jq took test/x.bats.bak and read lib/e.sh.
  run runner_facts
  refute_line --partial "lib/e.sh"
  refute_line "$(printf 'exec\tjq')"
}

@test "observation.awk: the facts as one struct of sorted arrays" {
  @split parts "$(fixture_facts)"
  run printing @run_awk "$FIXTURES/observation.awk" "$parts" \
    --load "$SHELLOPS_DIR/lib/testing/testing.awk"
  assert_success
  assert_equal "$(json_of "$(field '.reads')")" '[".envrc","bin/tool","lib/a.sh","lib/b/c.sh","lib/b/d.sh","lib/e.sh","test/x.bats"]'
  assert_equal "$(json_of "$(field '.probes')")" '["lib/missing.sh"]'
  assert_equal "$(json_of "$(field '.execs')")" '["bash","tool"]'
  assert_equal "$(json_of "$(field '.connects')")" '["93.184.216.34","::1"]'
}

@test "observation.awk: no facts is four empty arrays" {
  @arr empty
  run printing @run_awk "$FIXTURES/observation.awk" "$empty" \
    --load "$SHELLOPS_DIR/lib/testing/testing.awk"
  assert_struct '{"reads":[],"probes":[],"execs":[],"connects":[]}'
}

@test "permitted: false without strace on the PATH" {
  mkdir -p "$BATS_TEST_TMPDIR/empty"
  PATH="$BATS_TEST_TMPDIR/empty" run __testing__trace__permitted
  assert_output false
}

@test "record: refuses when the host cannot trace, naming why" {
  mkdir -p "$BATS_TEST_TMPDIR/empty"
  PATH="$BATS_TEST_TMPDIR/empty" run __testing__trace__record "$BATS_TEST_TMPDIR/trace.txt" true
  assert_failure
  assert_output --partial "cannot trace"
}

@test "record: records a command, returns its status, and the trace reads back its files" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'y\n' > "$TEST_PROJ/lib/untracked.sh"
  track_files lib/a.sh
  trace="$BATS_TEST_TMPDIR/trace.txt"

  cd "$TEST_PROJ"
  run __testing__trace__record "$trace" sh -c 'cat lib/a.sh lib/untracked.sh lib/absent.sh >/dev/null 2>&1; exit 3'
  assert_failure 3
  [ -s "$trace" ]

  run __testing__trace__observation "$trace"
  assert_success
  assert_equal "$(json_of "$(field '.reads')")" '["lib/a.sh"]'
  assert_equal "$(json_of "$(field '.probes')")" '["lib/absent.sh"]'
  assert_equal "$(json_of "$(field '.connects')")" '[]'
  @get execs "$output" '.execs'
  @len count "$execs"
  [ "$count" -ge 1 ]
}
