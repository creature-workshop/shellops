#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/cli/doc-comment-check"
}

# A throwaway git repo so the staged-mode tests have an index to diff against.
init_repo() {
  __repo="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$__repo"
  git -C "$__repo" init -q
  git -C "$__repo" config user.email t@example.com
  git -C "$__repo" config user.name tester
}

# ==========================================================================
# lint_doc_comments -- flags function doc-blocks written as multi-line #
# ==========================================================================

@test "lint_doc_comments: flags a multi-line # doc-block above a function" {
  __fixture="$BATS_TEST_TMPDIR/f.sh"
  cat > "$__fixture" <<'FIX'
# Collects the args into a list.
# POSIX sh cannot write the caller's argv.
parse_args() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_failure
  assert_output --partial "f.sh:1:"
  assert_output --partial "use a heredoc doc block"
}

@test "lint_doc_comments: flags the @-sigil function form" {
  __fixture="$BATS_TEST_TMPDIR/at.sh"
  cat > "$__fixture" <<'FIX'
# Reads a value.
# Falls back to a default.
@get() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_failure
  assert_output --partial "at.sh:1:"
}

# ==========================================================================
# lint_doc_comments -- accepts the conforming and non-doc cases
# ==========================================================================

@test "lint_doc_comments: accepts a heredoc doc block above a function" {
  __fixture="$BATS_TEST_TMPDIR/ok.sh"
  cat > "$__fixture" <<'FIX'
: <<'DOC'
Collects the args into a list.
POSIX sh cannot write the caller's argv.
DOC
parse_args() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments: ignores a single-line # comment above a function" {
  __fixture="$BATS_TEST_TMPDIR/one.sh"
  printf '# a one-line note\nparse_args() {\n  echo hi\n}\n' > "$__fixture"

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments: ignores a multi-line note not above a function" {
  __fixture="$BATS_TEST_TMPDIR/inline.sh"
  cat > "$__fixture" <<'FIX'
main() {
  # Rebuild the argv from the list (POSIX sh has no
  # arrays); IFS is restored right after.
  set -- a b
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments: ignores # lines inside a heredoc body" {
  __fixture="$BATS_TEST_TMPDIR/heredoc.sh"
  cat > "$__fixture" <<'FIX'
usage() {
  cat <<EOF
# this is not a comment
# it is heredoc prose
EOF
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments: an allow marker exempts the block" {
  __fixture="$BATS_TEST_TMPDIR/allow.sh"
  cat > "$__fixture" <<'FIX'
# doc-comment-check: allow -- generated header, kept verbatim
# Collects the args into a list.
# POSIX sh cannot write the caller's argv.
parse_args() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

# ==========================================================================
# lint_doc_comments -- .added_only only flags newly added blocks
# ==========================================================================

@test "lint_doc_comments .added_only: flags a block added in the staged diff" {
  init_repo
  printf 'echo base\n' > "$__repo/f.sh"
  git -C "$__repo" add f.sh
  git -C "$__repo" commit -qm base

  cat >> "$__repo/f.sh" <<'FIX'
# documents foo
# second line
foo() {
  echo hi
}
FIX
  git -C "$__repo" add f.sh

  PROJ="$__repo" run lint_doc_comments "$(@obj '.added_only' true)" f.sh
  assert_failure
  assert_output --partial "f.sh:2:"
}

@test "lint_doc_comments .added_only: ignores a pre-existing block when the change is elsewhere" {
  init_repo
  cat > "$__repo/f.sh" <<'FIX'
# documents foo
# second line
foo() {
  echo hi
}
FIX
  git -C "$__repo" add f.sh
  git -C "$__repo" commit -qm base

  printf 'echo more\n' >> "$__repo/f.sh"
  git -C "$__repo" add f.sh

  PROJ="$__repo" run lint_doc_comments "$(@obj '.added_only' true)" f.sh
  assert_success
  assert_output ""
}

# ==========================================================================
# git_staged_added_lines -- new-file line numbers of staged additions
# ==========================================================================

@test "git_staged_added_lines: reports the new-file line numbers added" {
  init_repo
  printf 'a\nb\nc\n' > "$__repo/f.txt"
  git -C "$__repo" add f.txt
  git -C "$__repo" commit -qm base

  printf 'a\nb\nNEW\nc\n' > "$__repo/f.txt"
  git -C "$__repo" add f.txt

  PROJ="$__repo" run git_staged_added_lines f.txt
  assert_success
  assert_output "3"
}

# ==========================================================================
# discovery
# ==========================================================================

@test "discover_files: includes first-party shell and excludes vendored tests" {
  PROJ="$SHELLOPS_DIR" run discover_files
  assert_success
  assert_output --partial "/cli/doc-comment-check"
  refute_output --partial "/test/lib/"
}

@test "discover_files: skips git-ignored directories" {
  init_repo
  mkdir -p "$__repo/cli" "$__repo/junk"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__repo/cli/ok"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__repo/junk/stale"
  printf 'junk/\n' > "$__repo/.gitignore"
  git -C "$__repo" add cli/ok .gitignore
  git -C "$__repo" commit -qm init

  PROJ="$__repo" run discover_files
  assert_success
  assert_output --partial "/cli/ok"
  refute_output --partial "junk"
}

@test "filter_shell_files: an explicit untracked shell file is still kept" {
  __f="$BATS_RUN_TMPDIR/doc-comment-check-cli/$BATS_TEST_NUMBER/untracked.sh"
  mkdir -p "$(dirname "$__f")"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__f"

  run filter_shell_files "$__f"
  assert_success
  assert_output --partial "untracked.sh"
}

# ==========================================================================
# lint_doc_comments -- file-scope DOC + USAGE
# ==========================================================================

@test "lint_doc_comments: flags a file-scope DOC in a file that defines USAGE" {
  __fixture="$BATS_TEST_TMPDIR/both.sh"
  cat > "$__fixture" <<'FIX'
: <<'DOC'
A file header that duplicates --help.
DOC

USAGE="$(cat <<EOF
Usage: ops both
EOF
)"

main() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_failure
  assert_output --partial "both.sh:1:"
  assert_output --partial "USAGE is the file doc"
}

@test "lint_doc_comments: accepts USAGE with no file-scope DOC" {
  __fixture="$BATS_TEST_TMPDIR/usage-only.sh"
  cat > "$__fixture" <<'FIX'
USAGE="$(cat <<EOF
Usage: ops usage-only
EOF
)"

main() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments: accepts a file-scope DOC when USAGE is absent" {
  __fixture="$BATS_TEST_TMPDIR/doc-only.sh"
  cat > "$__fixture" <<'FIX'
: <<'DOC'
Library header; this file is not a CLI entrypoint.
DOC

helper() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments: does not treat a function DOC as file-scope" {
  __fixture="$BATS_TEST_TMPDIR/fn-doc.sh"
  cat > "$__fixture" <<'FIX'
USAGE="$(cat <<EOF
Usage: ops fn-doc
EOF
)"

: <<'DOC'
Collects the args into a list.
DOC
parse_args() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments: USAGE heredoc prose is not a function opener" {
  __fixture="$BATS_TEST_TMPDIR/usage-prose.sh"
  cat > "$__fixture" <<'FIX'
USAGE="$(cat <<EOF
Usage: ops usage-prose
foo() {
EOF
)"

: <<'DOC'
Still file-scope: the foo() above lives in USAGE prose.
DOC

FLAG=false

main() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_failure
  assert_output --partial "USAGE is the file doc"
}

@test "lint_doc_comments: an allow marker exempts a file-scope DOC" {
  __fixture="$BATS_TEST_TMPDIR/allow-usage.sh"
  cat > "$__fixture" <<'FIX'
# doc-comment-check: allow -- keep both while the USAGE rewrite lands
: <<'DOC'
A file header that duplicates --help.
DOC

USAGE="$(cat <<EOF
Usage: ops allow-usage
EOF
)"

main() {
  echo hi
}
FIX

  run lint_doc_comments "$(@obj)" "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_doc_comments .added_only: flags a file-scope DOC added in the staged diff" {
  init_repo
  cat > "$__repo/f.sh" <<'FIX'
USAGE="$(cat <<EOF
Usage: ops f
EOF
)"

main() {
  echo hi
}
FIX
  git -C "$__repo" add f.sh
  git -C "$__repo" commit -qm base

  cat > "$__repo/f.sh" <<'FIX'
: <<'DOC'
A file header that duplicates --help.
DOC

USAGE="$(cat <<EOF
Usage: ops f
EOF
)"

main() {
  echo hi
}
FIX
  git -C "$__repo" add f.sh

  PROJ="$__repo" run lint_doc_comments "$(@obj '.added_only' true)" f.sh
  assert_failure
  assert_output --partial "f.sh:1:"
}

@test "lint_doc_comments .added_only: ignores a pre-existing file-scope DOC when the change is elsewhere" {
  init_repo
  cat > "$__repo/f.sh" <<'FIX'
: <<'DOC'
A file header that duplicates --help.
DOC

USAGE="$(cat <<EOF
Usage: ops f
EOF
)"

main() {
  echo hi
}
FIX
  git -C "$__repo" add f.sh
  git -C "$__repo" commit -qm base

  printf 'echo more\n' >> "$__repo/f.sh"
  git -C "$__repo" add f.sh

  PROJ="$__repo" run lint_doc_comments "$(@obj '.added_only' true)" f.sh
  assert_success
  assert_output ""
}
