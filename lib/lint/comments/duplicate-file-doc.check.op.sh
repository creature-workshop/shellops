#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/comments/api.sh"

:<<'DOC'
The duplicate-file-doc check: one lint check plugin. See lib/lint/registry.sh
for what the roles mean.
DOC
@check.duplicate-file-doc() {
  @summary() {
    printf '%s\n' "An entrypoint's usage is its file doc; it does not also carry a doc block above the code."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    comment_lint_no_duplicate_file_doc "$@"
  }
}
