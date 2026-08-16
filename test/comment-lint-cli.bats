#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/lint/comments/api.sh"
}

# Writes <content> to a uniquely named fixture under the test tmpdir and echoes
# its path, so each case gets a file the linters will treat as shell source.
fixture() {
  __fixture__path="$BATS_TEST_TMPDIR/${1}"
  mkdir -p "$(dirname "$__fixture__path")"
  cat > "$__fixture__path"
  printf '%s' "$__fixture__path"
}

# Like fixture, but outside any directory named "test": BATS_TEST_TMPDIR sits at
# <run tmpdir>/test/<n>, and cli/comment-lint skips test paths, so a fixture
# written there would be silently dropped and the assertion would pass vacuously.
cli_fixture() {
  __cli_fixture__path="$BATS_RUN_TMPDIR/comment-lint-cli/$BATS_TEST_NUMBER/${1}"
  mkdir -p "$(dirname "$__cli_fixture__path")"
  cat > "$__cli_fixture__path"
  printf '%s' "$__cli_fixture__path"
}

# ==========================================================================
# comment_lint_no_duplicate_file_doc
# ==========================================================================

@test "duplicate file doc: flags an entrypoint carrying a doc block and a USAGE" {
  __f="$(fixture cli/both.sh <<'FIX'
#!/usr/bin/env bash

: <<'DOC'
Applies the labels a review earned.
DOC

USAGE="$(cat <<EOF
Applies the labels a review earned.
EOF
)"

main() {
  log "$USAGE"
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_failure
  assert_output --partial "cli/both.sh:3:"
  assert_output --partial "An entrypoint's usage is its file doc"
}

@test "duplicate file doc: flags a usage defined as a function, not a variable" {
  __f="$(fixture cli/dynamic.sh <<'FIX'
#!/usr/bin/env bash

: <<'DOC'
Installs the registered tools.
DOC

__tools_api__lockfile="$PROJ/ops.lock"

main() {
  case "$1" in
    -h|--help) __tools_api__usage; exit 0 ;;
  esac
}

__tools_api__usage() {
  printf 'Usage: ops install\n'
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_failure
  assert_output --partial "cli/dynamic.sh:3:"
}

@test "duplicate file doc: accepts a doc block sitting on the file's first function" {
  __f="$(fixture cli/first_function.sh <<'FIX'
#!/usr/bin/env bash

USAGE="$(cat <<EOF
Applies the labels a review earned.
EOF
)"

: <<'DOC'
Reads the labels off the review being built.
DOC
read_labels() {
  printf 'type/feature\n'
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_success
  assert_output ""
}

@test "duplicate file doc: accepts an entrypoint whose only doc is its usage" {
  __f="$(fixture cli/usage_only.sh <<'FIX'
#!/usr/bin/env bash

USAGE="$(cat <<EOF
Applies the labels a review earned.
EOF
)"

main() {
  log "$USAGE"
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_success
  assert_output ""
}

@test "duplicate file doc: accepts a doc block that documents a function" {
  __f="$(fixture cli/function_doc.sh <<'FIX'
#!/usr/bin/env bash

USAGE="$(cat <<EOF
Applies the labels a review earned.
EOF
)"

: <<'DOC'
Reads the labels off the review being built.
DOC
read_labels() {
  printf 'type/feature\n'
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_success
  assert_output ""
}

@test "duplicate file doc: accepts an entrypoint with a file doc and no usage" {
  __f="$(fixture cli/doc_only.sh <<'FIX'
#!/usr/bin/env bash

: <<'DOC'
Posts a comment asking for issue references.
DOC

main() {
  printf 'posted\n'
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_success
  assert_output ""
}

@test "duplicate file doc: leaves library modules alone, having no usage to duplicate" {
  __f="$(fixture lib/thing/api.sh <<'FIX'
#!/bin/sh

: <<'DOC'
Reading things.
DOC

USAGE="unused"

read_thing() {
  printf 'thing\n'
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_success
  assert_output ""
}

# ==========================================================================
# cli/comment-lint -- check selection and file filtering
# ==========================================================================

@test "cli: --check rejects an unknown check name" {
  run "$SHELLOPS_DIR/cli/comment-lint" --check bogus
  assert_failure
  assert_output --partial "Unknown --check name: 'bogus'"
  assert_output --partial "Expected one of: duplicate-file-doc"
}

@test "cli: reports an entrypoint that documents itself twice" {
  __f="$(cli_fixture cli/both.sh <<'FIX'
#!/usr/bin/env bash

: <<'DOC'
Applies the labels a review earned.
DOC

import "$SHELLOPS_DIR/lib/labels/api.sh"

USAGE="$(cat <<EOF
Applies the labels a review earned.
EOF
)"

main() {
  log "$USAGE"
}
FIX
)"

  run "$SHELLOPS_DIR/cli/comment-lint" "$__f"
  assert_failure
  assert_output --partial "An entrypoint's usage is its file doc"
}

@test "cli: skips files that are not shell sources" {
  __f="$(cli_fixture notes.md <<'FIX'
A doc block opens with `: <<'DOC'`.
FIX
)"

  run "$SHELLOPS_DIR/cli/comment-lint" "$__f"
  assert_success
  assert_output ""
}

@test "cli: skips test sources, which document themselves as cases" {
  __f="$(cli_fixture test/some_helper.sh <<'FIX'
: <<'DOC'
Applies the labels a review earned.
DOC
build() {
  printf 'built\n'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/comment-lint" "$__f"
  assert_success
  assert_output ""
}

@test "cli: skips a planning tree the same way it skips a test tree" {
  __f="$(cli_fixture planning/proto.sh <<'FIX'
: <<'DOC'
Applies the labels a review earned.
DOC
build() {
  printf 'built\n'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/comment-lint" "$__f"
  assert_success
  assert_output ""
}
