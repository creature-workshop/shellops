#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/lint/api.sh"

:<<'DOC'
The empty-literals check: one lint check plugin. See lib/lint/registry.sh
for what the roles mean.
DOC
@check.empty-literals() {
  @summary() {
    printf '%s\n' "Empty arrays and objects are built with @arr and @obj, never written out as literals."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    structs_lint_no_empty_literals "$@"
  }
}
