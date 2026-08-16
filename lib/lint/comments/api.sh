#!/bin/sh

: <<'DOC'
Enforcement for the shape of comments: where documentation lives and what
belongs in it. The checks share the scanners and the doc-block classification
because they all read the same thing -- the prose a shell source carries about
itself -- and differ only in what they object to.

Each check is a detector awk over lib/lint/scan.awk and doc_block.awk, driven
through one audit function.
DOC

import "$SHELLOPS_DIR/lib/git/api.sh"

# Absolute paths so the awk programs resolve regardless of the caller's cwd.
# Heredoc tracking comes from the shared lib/lint scanner runtime.
__comment_lint__DIR="$SHELLOPS_DIR/lib/lint/comments"
__comment_lint__RUNTIME="$SHELLOPS_DIR/lib/lint/scan.awk"

: <<'DOC'
The usage check applies to entrypoints -- the files under cli/ and actions/ that
a person runs -- because only those have a usage for a file doc to duplicate.
DOC
__comment_lint__is_entrypoint() {
  case "$1" in
    */cli/*|cli/*|*/actions/*|actions/*) return 0 ;;
  esac
  return 1
}

# True when <file> is out of scope for the check driven by <detector>.
__comment_lint__is_exempt() {
  [ "$1" = duplicate_file_doc.awk ] && ! __comment_lint__is_entrypoint "$2"
}

# Prints every finding <detector> reports in <file>, as "<file>:<lineno>: <why>".
__comment_lint__scan_file() {
  [ -f "$2" ] || return 0

  awk \
    -v fname="$2" \
    -f "$__comment_lint__RUNTIME" \
    -f "$__comment_lint__DIR/doc_block.awk" \
    -f "$__comment_lint__DIR/$1" \
    "$2"
}

: <<'DOC'
  Runs <detector> over <files...>, printing every offender it finds rather than
  stopping at the first.

  Usage: __comment_lint__audit <detector> <files...>

  Returns 0 when every file is clean, 1 otherwise.
DOC
__comment_lint__audit() {
  __comment_lint__audit__detector="$1"
  shift
  __comment_lint__audit__violations=0

  for __comment_lint__audit__file in "$@"; do
    __comment_lint__is_exempt \
      "$__comment_lint__audit__detector" "$__comment_lint__audit__file" && continue

    __comment_lint__audit__hits="$(
      __comment_lint__scan_file \
        "$__comment_lint__audit__detector" "$__comment_lint__audit__file"
    )"

    [ -n "$__comment_lint__audit__hits" ] || continue
    log "$__comment_lint__audit__hits"
    __comment_lint__audit__violations=1
  done

  return "$__comment_lint__audit__violations"
}

# Reports <headline> as an error, then each remaining argument as a hint line.
__comment_lint__reject() {
  error "$1"
  shift

  for __comment_lint__reject__hint in "$@"; do
    hint "$__comment_lint__reject__hint"
  done
}

: <<'DOC'
  Rejects an entrypoint that documents itself twice: a doc block above the code
  as well as the usage its --help prints. The usage is the file doc -- the same
  subject, addressed to the reader who asked for it -- so the second copy has no
  audience of its own and only drifts from the first.

  Delete the top-of-file block. The usage already is the file doc; nothing in
  the second copy is needed once that is so.

  Usage: comment_lint_no_duplicate_file_doc <files...>

  Returns 0 if no entrypoint carries both, 1 otherwise (offenders printed to
  stderr).
DOC
comment_lint_no_duplicate_file_doc() {
  __comment_lint__audit duplicate_file_doc.awk "$@" && return 0

  __comment_lint__reject "An entrypoint's usage is its file doc; it must not also carry one above the code." \
    "Delete the top-of-file doc block."
  return 1
}
