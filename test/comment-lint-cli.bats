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

@test "duplicate file doc: flags a USAGE before the first function, wherever the file sits" {
  __f="$(fixture init <<'FIX'
#!/usr/bin/env bash

: <<'DOC'
Initializes a consumer repository for shellops.
DOC

USAGE="$(cat <<EOF
Initializes a consumer repository for shellops.
EOF
)"

main() {
  log "$USAGE"
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_failure
  assert_output --partial "init:3:"
}

@test "duplicate file doc: flags a usage function defined far below the code it describes" {
  __f="$(fixture lib/thing/dispatch.sh <<'FIX'
#!/bin/sh

: <<'DOC'
Dispatches a thing to the reader that handles it.
DOC

THINGS_DIR="$SHELLOPS_DIR/things"

main() {
  dispatch_usage
}

dispatch_usage() {
  printf 'Usage: dispatch <thing>\n'
}
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_failure
  assert_output --partial "lib/thing/dispatch.sh:3:"
}

@test "duplicate file doc: reads a USAGE below the first function as that code's own string" {
  __f="$(fixture lib/thing/api.sh <<'FIX'
#!/bin/sh

: <<'DOC'
Reading things.
DOC

THINGS_DIR="$SHELLOPS_DIR/things"

read_thing() {
  printf 'thing\n'
}

USAGE="unused"
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_success
  assert_output ""
}

@test "duplicate file doc: leaves a floating doc block below the first function alone" {
  __f="$(fixture cli/late_block.sh <<'FIX'
#!/usr/bin/env bash

USAGE="$(cat <<EOF
Applies the labels a review earned.
EOF
)"

main() {
  log "$USAGE"
}

: <<'DOC'
The label set a review can earn, in the order they are applied.
DOC

LABELS="type/feature type/fix"
FIX
)"

  run comment_lint_no_duplicate_file_doc "$__f"
  assert_success
  assert_output ""
}

# ==========================================================================
# comment_lint_no_oversized_doc_block
# ==========================================================================

@test "oversized doc block: flags a function doc past the twelve-line cap" {
  __f="$(fixture lib/wordy.sh <<'FIX'
: <<'DOC'
One line of it.
Two lines of it.
Three lines of it.
Four lines of it.
Five lines of it.
Six lines of it.
Seven lines of it.
Eight lines of it.
Nine lines of it.
Ten lines of it.
Eleven lines of it.
Twelve lines of it.
Thirteen lines of it.
DOC
speak() {
  printf 'spoken\n'
}
FIX
)"

  run comment_lint_no_oversized_doc_block "$__f"
  assert_failure
  assert_output --partial "function doc doc block runs 13 prose lines (cap 12)"
}

@test "oversized doc block: gives the module header the wider cap" {
  __f="$(fixture lib/header.sh <<'FIX'
#!/bin/sh

: <<'DOC'
One line of it.
Two lines of it.
Three lines of it.
Four lines of it.
Five lines of it.
Six lines of it.
Seven lines of it.
Eight lines of it.
Nine lines of it.
Ten lines of it.
Eleven lines of it.
Twelve lines of it.
Thirteen lines of it.
DOC

import "$SHELLOPS_DIR/lib/thing/api.sh"

speak() {
  printf 'spoken\n'
}
FIX
)"

  run comment_lint_no_oversized_doc_block "$__f"
  assert_success
  assert_output ""
}

@test "oversized doc block: treats a block sitting on a function as a function doc" {
  __f="$(fixture lib/first_is_a_function.sh <<'FIX'
#!/bin/sh

: <<'DOC'
One line of it.
Two lines of it.
Three lines of it.
Four lines of it.
Five lines of it.
Six lines of it.
Seven lines of it.
Eight lines of it.
Nine lines of it.
Ten lines of it.
Eleven lines of it.
Twelve lines of it.
Thirteen lines of it.
DOC
speak() {
  printf 'spoken\n'
}
FIX
)"

  run comment_lint_no_oversized_doc_block "$__f"
  assert_failure
  assert_output --partial "function doc doc block runs 13 prose lines (cap 12)"
}

@test "oversized doc block: does not count blank lines, sections, or their content" {
  __f="$(fixture lib/tabulated.sh <<'FIX'
: <<'DOC'
One line of it.
Two lines of it.
Three lines of it.

Parameters:
  first   the first of them
  second  the second of them
  third   the third of them
  fourth  the fourth of them
  fifth   the fifth of them
  sixth   the sixth of them
  seventh the seventh of them
  eighth  the eighth of them
  ninth   the ninth of them
  tenth   the tenth of them

Returns:
  the tabulated thing
DOC
tabulate() {
  printf 'tabulated\n'
}
FIX
)"

  run comment_lint_no_oversized_doc_block "$__f"
  assert_success
  assert_output ""
}

@test "oversized doc block: measures indentation against the block's own baseline" {
  __f="$(fixture lib/indented.sh <<'FIX'
: <<'DOC'
  One line of it.
  Two lines of it.
  Three lines of it.
  Four lines of it.
  Five lines of it.
  Six lines of it.
  Seven lines of it.
  Eight lines of it.
  Nine lines of it.
  Ten lines of it.
  Eleven lines of it.
  Twelve lines of it.
  Thirteen lines of it.
DOC
speak() {
  printf 'spoken\n'
}
FIX
)"

  run comment_lint_no_oversized_doc_block "$__f"
  assert_failure
  assert_output --partial "runs 13 prose lines"
}

@test "oversized doc block: leaves a long run of # comments alone" {
  __f="$(fixture lib/rationale.sh <<'FIX'
# One line of it.
# Two lines of it.
# Three lines of it.
# Four lines of it.
# Five lines of it.
# Six lines of it.
# Seven lines of it.
# Eight lines of it.
# Nine lines of it.
# Ten lines of it.
# Eleven lines of it.
# Twelve lines of it.
# Thirteen lines of it.
git config --global http.extraheader "$AUTH"
FIX
)"

  run comment_lint_no_oversized_doc_block "$__f"
  assert_success
  assert_output ""
}

@test "oversized doc block: leaves a long data heredoc alone" {
  __f="$(fixture lib/usage_text.sh <<'FIX'
speak() {
  cat <<EOF
One line of it.
Two lines of it.
Three lines of it.
Four lines of it.
Five lines of it.
Six lines of it.
Seven lines of it.
Eight lines of it.
Nine lines of it.
Ten lines of it.
Eleven lines of it.
Twelve lines of it.
Thirteen lines of it.
EOF
}
FIX
)"

  run comment_lint_no_oversized_doc_block "$__f"
  assert_success
  assert_output ""
}

# ==========================================================================
# comment_lint_no_backward_reference
# ==========================================================================

@test "backward reference: flags the markers in a doc block" {
  __f="$(fixture lib/history.sh <<'FIX'
: <<'DOC'
Resolves a suite, formerly "colocate".
DOC
resolve() {
  printf 'resolved\n'
}
FIX
)"

  run comment_lint_no_backward_reference "$__f"
  assert_failure
  assert_output --partial "lib/history.sh:2:"
  assert_output --partial "Comments describe what the code does now"
}

@test "backward reference: flags the markers in a # comment" {
  __f="$(fixture lib/inline.sh <<'FIX'
resolve() {
  # This used to be a lookup table.
  printf 'resolved\n'
}
FIX
)"

  run comment_lint_no_backward_reference "$__f"
  assert_failure
  assert_output --partial "lib/inline.sh:2:"
}

@test "backward reference: accepts 'used to' meaning a purpose" {
  __f="$(fixture lib/purpose.sh <<'FIX'
# The type pattern, used to guard mutations against the wrong container.
resolve() {
  printf 'resolved\n'
}
FIX
)"

  run comment_lint_no_backward_reference "$__f"
  assert_success
  assert_output ""
}

@test "backward reference: accepts 'no longer' describing a present condition" {
  __f="$(fixture lib/condition.sh <<'FIX'
: <<'DOC'
Drops the area paths that no longer exist on disk.
DOC
prune() {
  printf 'pruned\n'
}
FIX
)"

  run comment_lint_no_backward_reference "$__f"
  assert_success
  assert_output ""
}

@test "backward reference: accepts hyphen-joined 'previously' modifying a noun" {
  __f="$(fixture lib/adjective.sh <<'FIX'
: <<'DOC'
Reports when a previously-clean repo grows unmapped paths.
DOC
report() {
  printf 'reported\n'
}
FIX
)"

  run comment_lint_no_backward_reference "$__f"
  assert_success
  assert_output ""
}

@test "backward reference: leaves data heredocs alone, being output not commentary" {
  __f="$(fixture lib/help_text.sh <<'FIX'
speak() {
  cat <<EOF
Reads the manifest, formerly known as the lockfile.
EOF
}
FIX
)"

  run comment_lint_no_backward_reference "$__f"
  assert_success
  assert_output ""
}

# ==========================================================================
# comment_lint_no_doc_block_tracker
# ==========================================================================

@test "doc block tracker: flags a marker inside a doc block" {
  __f="$(fixture lib/pending.sh <<'FIX'
: <<'DOC'
Reports whether the version parses.

TODO(OPS-237): the builtin duplicates this and should reuse it.
DOC
is_valid() {
  printf 'true\n'
}
FIX
)"

  run comment_lint_no_doc_block_tracker "$__f"
  assert_failure
  assert_output --partial "lib/pending.sh:4:"
  assert_output --partial "Doc blocks state the contract"
}

@test "doc block tracker: leaves a marker beside code alone" {
  __f="$(fixture lib/beside.sh <<'FIX'
is_valid() {
  # TODO(OPS-237): fold this into the shared matcher.
  printf 'true\n'
}
FIX
)"

  run comment_lint_no_doc_block_tracker "$__f"
  assert_success
  assert_output ""
}

@test "doc block tracker: leaves a bare issue id in a doc block alone" {
  __f="$(fixture lib/example.sh <<'FIX'
: <<'DOC'
Pre-fills from the branch name (e.g. jeff/ops-82-something -> OPS-82).
DOC
prefill() {
  printf 'OPS-82\n'
}
FIX
)"

  run comment_lint_no_doc_block_tracker "$__f"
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
  assert_output --partial "duplicate-file-doc oversized-doc-block"
}

@test "cli: --check narrows to the one check named" {
  __f="$(cli_fixture lib/tracked.sh <<'FIX'
: <<'DOC'
Reports whether the version parses.

TODO(OPS-237): the builtin duplicates this.
DOC
is_valid() {
  printf 'true\n'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/comment-lint" --check backward-reference "$__f"
  assert_success

  run "$SHELLOPS_DIR/cli/comment-lint" --check doc-block-tracker "$__f"
  assert_failure
}

@test "cli: with no --check, every check runs and each is reported" {
  __f="$(cli_fixture lib/messy.sh <<'FIX'
: <<'DOC'
Reports whether the version parses, formerly "is_semver".

TODO(OPS-237): the builtin duplicates this.
DOC
is_valid() {
  printf 'true\n'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/comment-lint" "$__f"
  assert_failure
  assert_output --partial "Comments describe what the code does now"
  assert_output --partial "Doc blocks state the contract"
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
Builds a fixture, formerly "make_file".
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
