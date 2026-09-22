#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/comments/api.sh"

:<<'DOC'
The doc-spacing check: one lint check plugin. See lib/lint/registry.sh
for what the roles mean.
DOC
@check.doc-spacing() {
  @summary() {
    printf '%s\n' "A doc block or a typed comment sits below a blank line, so the eye finds where the entry above it ends."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Put a blank line above the doc block or the # CONST:/# VAR: line. The" \
      "first line of the file and a doc below a directive need none. Mark a" \
      "case this rule did not foresee with '# doc-spacing-check: allow' and" \
      "say why."
  }

  @run() {
    lint__comments__comment_lint_doc_spacing "$@"
  }
}
