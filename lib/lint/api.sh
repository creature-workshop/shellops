#!/bin/sh

: <<'DOC'
API for linting and formatting checks.

Note: structs API enforcement (rejecting raw jq/opx) lives with the module it
polices, in lib/structs/lint/api.sh.
DOC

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
