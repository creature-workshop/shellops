#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/comments/api.sh"

:<<'DOC'
The oversized-doc-block check: one lint check plugin. See
lib/lint/registry.sh for what the roles mean.
DOC
@check.oversized-doc-block() {
  @summary() {
    printf '%s\n' "A doc block's prose stays within the cap for its kind; labelled reference sections are not counted."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    comment_lint_no_oversized_doc_block "$@"
  }
}
