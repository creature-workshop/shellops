#!/bin/sh

: <<'DOC'
Enforcement for the shape of comments: where documentation lives, how much of it
there is, and what belongs in it. Four checks share the scanners and the
doc-block classification because they all read the same thing -- the prose a
shell source carries about itself -- and differ only in what they object to.

Each check is a detector awk over lib/lint/scan.awk and doc_block.awk, driven
through one audit function.
DOC

import "$SHELLOPS_DIR/lib/git/api.sh"

# Absolute paths so the awk programs resolve regardless of the caller's cwd.
# Heredoc tracking comes from the shared lib/lint scanner runtime.
__comment_lint__DIR="$SHELLOPS_DIR/lib/lint/comments"
__comment_lint__RUNTIME="$SHELLOPS_DIR/lib/lint/scan.awk"

: <<'DOC'
Prose-line caps for the two kinds of doc block.

Measured over the 588 doc blocks in this repository. Of 522 function docs, 516
sit at ten prose lines or fewer, four reach eleven, and the remaining two jump
straight to fourteen. Of 66 module headers, 55 sit at ten or fewer, a handful
run to sixteen, one reaches twenty-four, and two run past it. Each cap is set in
the gap the distribution leaves, so it admits every block written the way the
rest of them are and catches only the ones that broke away. A header gets twice
the allowance because it introduces a whole file rather than one function.
DOC
__comment_lint__FUNC_DOC_CAP=12
__comment_lint__MODULE_DOC_CAP=24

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

: <<'DOC'
Prints every finding <detector> reports in <file>, as "<file>:<lineno>: <why>".

Both caps are passed to every detector rather than only to the one that reads
them, so the invocation is the same shape whichever check is running.
DOC
__comment_lint__scan_file() {
  [ -f "$2" ] || return 0

  awk \
    -v fname="$2" \
    -v func_cap="$__comment_lint__FUNC_DOC_CAP" \
    -v header_cap="$__comment_lint__MODULE_DOC_CAP" \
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

: <<'DOC'
  Rejects a doc block whose prose outgrows what a doc is for. Only prose counts:
  blank lines, labelled sections, and the indented content beneath them are as
  long as the interface they describe, and a cap on those would be a cap on
  documenting an interface properly.

  Usage: comment_lint_no_oversized_doc_block <files...>

  Returns 0 if every block is within its cap, 1 otherwise (offenders printed to
  stderr).
DOC
comment_lint_no_oversized_doc_block() {
  __comment_lint__audit oversized_doc_block.awk "$@" && return 0

  __comment_lint__reject "Doc block prose runs past the cap for its kind." \
    "State the contract and stop; the mechanics are in the code underneath." \
    "Reference material stays free: put it under a labelled section (Usage," \
    "Flags, Parameters, Returns, Environment, ...) and it is not counted."
  return 1
}

: <<'DOC'
  Rejects comment prose written about the code's past. A comment describes what
  the code does now -- the reader has the current file and nothing else, so a
  sentence about an earlier shape sends them hunting for something that is not
  there. Doc blocks and `#` comments are both prose; heredoc data is not.

  Usage: comment_lint_no_backward_reference <files...>

  Returns 0 if no comment looks backward, 1 otherwise (offenders printed to
  stderr).
DOC
comment_lint_no_backward_reference() {
  __comment_lint__audit backward_reference.awk "$@" && return 0

  __comment_lint__reject "Comments describe what the code does now, not what it did before." \
    "Rewrite the sentence in the present tense; the change itself belongs in the commit message."
  return 1
}

: <<'DOC'
  Rejects a work-tracker marker inside a doc block. A doc block states a
  contract, and someone reading it to learn what the unit promises is not the
  audience for work that has not happened yet. Beside a line of code the same
  marker is fine: there it addresses whoever edits that line.

  Usage: comment_lint_no_doc_block_tracker <files...>

  Returns 0 if no doc block carries one, 1 otherwise (offenders printed to
  stderr).
DOC
comment_lint_no_doc_block_tracker() {
  __comment_lint__audit doc_block_tracker.awk "$@" && return 0

  __comment_lint__reject "Doc blocks state the contract; pending work belongs in the tracker." \
    "Open an issue for the outstanding work and take the paragraph out of the doc."
  return 1
}
