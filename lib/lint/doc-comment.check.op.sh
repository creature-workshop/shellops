#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/api.sh"

:<<'DOC'
The doc-comment check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.doc-comment() {
  @summary() {
    printf '%s\n' "A function's multi-line doc is a heredoc doc block, not a run of # comments."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Convert the flagged block to a heredoc doc block above the function, opened" \
      "on PUB_FUN or FUN as the function-label check says. If a block genuinely cannot be, mark it" \
      "'# doc-comment-check: allow' and explain why."
  }

  @run() {
    lint__doc_comments "$@"
  }
}
