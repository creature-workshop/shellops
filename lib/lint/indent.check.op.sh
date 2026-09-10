#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/api.sh"

:<<'DOC'
The indent check: one lint check plugin. See lib/lint/registry.sh for what
the roles mean. Bats files are shell, so tests are in scope.
DOC
@check.indent() {
  @summary() {
    printf '%s\n' "Leading whitespace is a multiple of the configured width, tabs only when allowed, and no line ends in whitespace; heredoc bodies are exempt."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code tests
  }

  @run() {
    lint_indent "$@"
  }
}
