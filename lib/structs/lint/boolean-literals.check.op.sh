#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/lint/api.sh"

:<<'DOC'
The boolean-literals check: one lint check plugin. See lib/lint/registry.sh
for what the roles mean.
DOC
@check.boolean-literals() {
  @summary() {
    printf '%s\n' "A boolean answer is @true, @false or @succeeds, never a printed true or false."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    structs_lint_no_boolean_literals "$@"
  }
}
