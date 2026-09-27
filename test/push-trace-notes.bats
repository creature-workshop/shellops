#!/usr/bin/env bats
# ops push-trace-notes: pushes the trace map's notes ref to origin, or the
# remote named, and a clone holding no notes succeeds with nothing to push.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/trace/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_TRACE_DIR="$TEST_TMP/trace"
  PROJ_DIR="$TEST_TMP/repo"
  git init -q -b main "$PROJ_DIR"
  git -C "$PROJ_DIR" config user.email t@t
  git -C "$PROJ_DIR" config user.name t
  git -C "$PROJ_DIR" commit -q --allow-empty -m M
  git init -q --bare -b main "$TEST_TMP/elsewhere.git"
  git -C "$PROJ_DIR" remote add origin "$TEST_TMP/elsewhere.git"
  git -C "$PROJ_DIR" push -q origin main
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

push_trace_notes() {
  PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/push-trace-notes" "$@"
}

# Notes a map on the repository's head, so the clone has notes to push.
note_head() {
  __note_head__commit="$(git -C "$PROJ_DIR" rev-parse HEAD)"
  PROJ="$PROJ_DIR" testing__trace__note_emit \
    "$(printf '{"commit":"%s","recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{}}' "$__note_head__commit")" \
    > /dev/null
}

@test "push-trace-notes: a clone holding no notes pushes nothing and succeeds" {
  run push_trace_notes
  assert_success
  run git -C "$TEST_TMP/elsewhere.git" rev-parse --verify --quiet refs/notes/testing-trace
  assert_failure
}

@test "push-trace-notes: pushes the notes ref to origin, or to the remote named" {
  note_head
  git init -q --bare -b main "$TEST_TMP/mirror.git"
  git -C "$PROJ_DIR" remote add mirror "$TEST_TMP/mirror.git"
  noted="$(git -C "$PROJ_DIR" rev-parse refs/notes/testing-trace)"

  run push_trace_notes
  assert_success
  assert_equal "$(git -C "$TEST_TMP/elsewhere.git" rev-parse refs/notes/testing-trace)" "$noted"

  run push_trace_notes --remote mirror
  assert_success
  assert_equal "$(git -C "$TEST_TMP/mirror.git" rev-parse refs/notes/testing-trace)" "$noted"
}

@test "push-trace-notes: a clone that git cannot read fails, and says so" {
  mkdir -p "$TEST_TMP/bin"
  printf '#!/bin/sh\nexit 127\n' > "$TEST_TMP/bin/git"
  chmod +x "$TEST_TMP/bin/git"
  note_head

  PATH="$TEST_TMP/bin:$PATH" run push_trace_notes
  assert_failure
  assert_output --partial "git cannot read this clone"
  run git -C "$TEST_TMP/elsewhere.git" rev-parse --verify --quiet refs/notes/testing-trace
  assert_failure
}

@test "push-trace-notes: a remote that refuses the push fails" {
  note_head
  git -C "$PROJ_DIR" remote set-url origin "$TEST_TMP/nowhere.git"

  run push_trace_notes
  assert_failure
}

@test "push-trace-notes: --help prints the usage" {
  run push_trace_notes --help
  assert_success
  assert_output --partial "Usage: ops push-trace-notes"
}
