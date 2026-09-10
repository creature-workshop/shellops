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

  @run() {
    lint_doc_comments "$@"
  }
}
