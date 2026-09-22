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

  @hint() {
    printf '%s\n' \
      "Reindent the flagged lines to the configured width, drop trailing" \
      "whitespace, and use tabs only where lint.json allows them; heredoc bodies" \
      "are exempt."
  }

  @run() {
    lint__indent "$@"
  }
}
