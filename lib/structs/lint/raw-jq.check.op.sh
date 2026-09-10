#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/lint/api.sh"

:<<'DOC'
The raw-jq check: one lint check plugin. See lib/lint/registry.sh for what
the roles mean.
DOC
@check.raw-jq() {
  @summary() {
    printf '%s\n' "No raw jq or opx outside the structs API; the @-sigil verbs are the surface."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    structs_lint_no_raw_jq "$@"
  }
}
