#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/lint/api.sh"

:<<'DOC'
The string-tests check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.string-tests() {
  @summary() {
    printf '%s\n' "A structs value is asked with @defined, never tested with -z or -n."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    structs_lint_no_string_tests "$@"
  }
}
