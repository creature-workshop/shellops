#!/usr/bin/env bats
# Covers `action govern suggest-version`: the comment it keeps on a code review
# for a plan, for no release, and unchanged on a rerun; the planning failure
# that fails the run; and that nothing here pushes.
#
# SC2016 is waived because stub bodies are single-quoted on purpose: their $1 /
# $PATH must reach the generated script literally, not expand as it is written.
# shellcheck disable=SC2317,SC2030,SC2031,SC2016

setup() {
  load helpers/setup.bash
  load helpers/exec_stub.bash

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/govern/suggest-version"
  # The adaptor loads on the first forge call, an import that would otherwise
  # run after SHELLOPS_DIR has moved to the stub tree.
  forge__load_adaptor gitlab

  exec_stub_reset
  export COMMENT_LOG="$BATS_TEST_TMPDIR/comments.log"
  : > "$COMMENT_LOG"
}

# The forge as the action sees it: a review in context, a token, the review's
# labels from the environment, and a comment store that records every write.
# EXISTING is the comments already on the review, oldest first.
stub_forge() {
  forge__review_in_context() { echo "7"; }
  forge__comment_token() { echo "bot-token"; }
  forge__code_review_comments() { printf '%s\n' "${EXISTING:-[]}"; }
  forge__create_review_comment() {
    printf 'create\n%s\n' "$2" >> "$COMMENT_LOG"
    @obj __stub_forge__out '.id' 'gid://gitlab/Note/9001'
    println "$__stub_forge__out"
  }
  forge__update_review_comment() {
    @get __stub_forge__comment_id "$1" '.comment_id'
    printf 'update %s\n%s\n' "$__stub_forge__comment_id" "$2" >> "$COMMENT_LOG"
    @get __stub_forge__id "$1" '.comment_id'
    @obj __stub_forge__out '.id' "$__stub_forge__id"
    println "$__stub_forge__out"
  }
  releases__record__get_latest() { echo "1.2.3"; }
}

@test "main: a plan is posted as a comment naming the version, its base and its labels" {
  stub_forge
  stub_exec cli/plan-version 'echo 1.3.0'
  stub_exec_forbidden cli/sync-manifest
  export CI_MERGE_REQUEST_LABELS="type/feature,area/cli"

  SHELLOPS_DIR="$EXEC_STUBS" run main

  assert_success
  assert_output --partial "Wrote the planned version (1.3.0) as comment gid://gitlab/Note/9001 on code review #7"

  run cat "$COMMENT_LOG"
  assert_line --index 0 "create"
  assert_line --index 1 "<!-- shellops:planned-version -->"
  assert_output --partial "**Planned version: 1.3.0**"
  assert_output --partial 'Planned against `1.2.3`'
  assert_output --partial '`area/cli`, `type/feature`'
}

@test "main: a review that bumps nothing says so, and still gets the comment" {
  stub_forge
  stub_exec cli/plan-version 'exit 0'
  export CI_MERGE_REQUEST_LABELS="type/docs"

  SHELLOPS_DIR="$EXEC_STUBS" run main

  assert_success
  assert_output --partial "Wrote the planned version (no release)"

  run cat "$COMMENT_LOG"
  assert_output --partial "**No release from this merge request**"
  assert_output --partial 'the version stays at `1.2.3`'
}

@test "main: an unchanged plan is not rewritten" {
  stub_forge
  stub_exec cli/plan-version 'echo 1.3.0'
  export CI_MERGE_REQUEST_LABELS="type/feature"
  @arr paths 'type/feature'
  body="$(planned_version_comment "1.3.0" "1.2.3" "$paths")"
  @obj existing '.id' 'gid://gitlab/Note/1001' '.body' "$(printf '%s\n%s' "$__suggest_version__MARKER" "$body")"
  export EXISTING
  @arr empty
  @push EXISTING "$empty" "$existing"

  SHELLOPS_DIR="$EXEC_STUBS" run main

  assert_success
  assert_output --partial "Planned-version comment already current (1.3.0)."
  [ ! -s "$COMMENT_LOG" ]
}

@test "main: a changed plan rewrites the comment in place" {
  stub_forge
  stub_exec cli/plan-version 'echo 2.0.0'
  export CI_MERGE_REQUEST_LABELS="type/breaking"
  @arr paths 'type/feature'
  body="$(planned_version_comment "1.3.0" "1.2.3" "$paths")"
  @obj existing '.id' 'gid://gitlab/Note/1001' '.body' "$(printf '%s\n%s' "$__suggest_version__MARKER" "$body")"
  export EXISTING
  @arr empty
  @push EXISTING "$empty" "$existing"

  SHELLOPS_DIR="$EXEC_STUBS" run main

  assert_success
  run cat "$COMMENT_LOG"
  assert_line --index 0 "update gid://gitlab/Note/1001"
  assert_output --partial "**Planned version: 2.0.0**"
}

@test "main: a planning failure fails the run before any comment" {
  stub_forge
  stub_exec cli/plan-version 'echo "contradictory channel labels" >&2; exit 1'

  SHELLOPS_DIR="$EXEC_STUBS" run main

  assert_failure
  assert_output --partial "version planning failed"
  [ ! -s "$COMMENT_LOG" ]
}

@test "main: no code review in context is an error" {
  stub_forge
  forge__review_in_context() { :; }

  run main

  assert_failure
  assert_output --partial "No code review number available"
}

@test "labels_said: code spans, comma-separated, or none" {
  @arr paths 'type/feature' 'area/cli'
  run labels_said "$paths"
  assert_output '`type/feature`, `area/cli`'

  @arr empty
  run labels_said "$empty"
  assert_output "none"
}

@test "parse_args: an unknown flag is rejected" {
  run parse_args --nope

  assert_failure
  assert_output --partial "Unknown option: --nope"
}

@test "parse_args: --help prints the usage and exits 0" {
  run parse_args --help

  assert_success
  assert_output --partial "action govern suggest-version"
}

@test "the action never pushes" {
  run grep -c 'git push' "$SHELLOPS_DIR/actions/govern/suggest-version"
  assert_output "0"
}
