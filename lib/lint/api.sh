#!/bin/sh

: <<'DOC'
API for linting and formatting checks.

Note: structs API enforcement (rejecting raw jq/opx) lives with the module it
polices, in lib/structs/lint/api.sh.
DOC

: <<'DOC'
  Line-level indentation check for shell sources: leading whitespace must be
  tab-free and a leading run of spaces must be a multiple of two; trailing
  whitespace is rejected too. Heredoc bodies are exempt, so doc-comments and
  embedded usage text are never policed.

  Backed by lib/lint/indent_scan.awk, which tracks only heredoc terminators and
  never parses shell structure -- so $(...), inline case/esac, multi-line
  continuations, and quoted programs cannot confuse it.

  Usage: lint_indent <files...>

  Returns 0 when every file is clean, 1 otherwise (offenders printed to stderr).
DOC
lint_indent() {
  __lint_indent__found=0

  for __lint_indent__file in "$@"; do
    [ -f "$__lint_indent__file" ] || continue

    __lint_indent__hits="$(awk -f "$SHELLOPS_DIR/lib/lint/indent_scan.awk" "$__lint_indent__file")"
    if [ -n "$__lint_indent__hits" ]; then
      log "$__lint_indent__hits"
      __lint_indent__found=1
    fi
  done

  if [ "$__lint_indent__found" -ne 0 ]; then
    error "Indentation must be tab-free and a multiple of 2 spaces."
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
