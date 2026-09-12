#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/lint/api.sh"

:<<'DOC'
The boolean-branches check: one lint check plugin. See lib/lint/registry.sh
for what the roles mean.
DOC
@check.boolean-branches() {
  @summary() {
    printf '%s\n' "An if/else that prints true and false is @succeeds <condition>."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    structs_lint_no_boolean_branches "$@"
  }
}
