#!/bin/sh

: <<'DOC'
API for linting and formatting checks.

Note: structs API enforcement (rejecting raw jq/opx) lives with the module it
polices, in lib/structs/lint/api.sh.
DOC

: <<'DOC'
  Line-level indentation check for shell sources, backed by
  lib/lint/indent_scan.awk (which exempts heredoc bodies, so doc-comments and
  embedded usage text are never policed).

  Honors two optional caller globals: INDENT_WIDTH, the required leading-space
  multiple (default 2), and INDENT_TABS, which permits leading tabs when true
  (default false rejects them). Trailing whitespace is always rejected.

  Usage: lint_indent <files...>

  Returns 0 when every file is clean, 1 otherwise (offenders printed to stderr).
DOC
lint_indent() {
  __lint_indent__found=0
  __lint_indent__width="${INDENT_WIDTH:-2}"

  __lint_indent__allow_tabs=0
  case "${INDENT_TABS:-false}" in
    true | 1 | yes) __lint_indent__allow_tabs=1 ;;
  esac

  for __lint_indent__file in "$@"; do
    [ -f "$__lint_indent__file" ] || continue

    __lint_indent__hits="$(awk \
      -v width="$__lint_indent__width" \
      -v allow_tabs="$__lint_indent__allow_tabs" \
      -f "$SHELLOPS_DIR/lib/lint/indent_scan.awk" \
      "$__lint_indent__file"
    )"
    if [ -n "$__lint_indent__hits" ]; then
      log "$__lint_indent__hits"
      __lint_indent__found=1
    fi
  done

  if [ "$__lint_indent__found" -ne 0 ]; then
    error "Indentation must be a multiple of $__lint_indent__width spaces."
    hint "Reindent the flagged lines; heredoc bodies are exempt."
    return 1
  fi

  return 0
}

: <<'DOC'
  Checks Go files for formatting issues using gofmt.

  Usage: lint_go [files...]

  If no files are provided, checks all Go files under go/.
  Returns 0 if all files are formatted, 1 otherwise.
DOC
lint_go() {
  __lint_go__repo_root="$(git rev-parse --show-toplevel)"

  if [ "$#" -eq 0 ]; then
    set -- "$__lint_go__repo_root/go/"
  fi

  __lint_go__unformatted="$(gofmt -l "$@" 2>/dev/null || true)"

  if [ -n "$__lint_go__unformatted" ]; then
    echo "The following Go files need formatting:"
    echo "$__lint_go__unformatted"
    echo ""
    echo "Run 'gofmt -w go/' to fix."
    return 1
  fi

  return 0
}

: <<'DOC'
  Checks Rust files for formatting issues using rustfmt.

  Usage: lint_rust

  Checks all Rust files in the crates workspace.
  Returns 0 if all files are formatted, 1 otherwise.
DOC
lint_rust() {
  __lint_rust__repo_root="$(git rev-parse --show-toplevel)"

  if ! cargo fmt --manifest-path "$__lint_rust__repo_root/crates/Cargo.toml" --all -- --check; then
    echo ""
    echo "Run 'cargo fmt --manifest-path crates/Cargo.toml --all' to fix."
    return 1
  fi

  return 0
}
