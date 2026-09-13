#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/lint/api.sh"

:<<'DOC'
The let-in-subshell check: one lint check plugin. See lib/lint/registry.sh
for what the roles mean.
DOC
@check.let-in-subshell() {
  @summary() {
    printf '%s\n' "@let and @unlet run as statements, never inside \$(...) or a pipe, where their bindings die with the subshell."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @run() {
    structs_lint_no_subshell_let "$@"
  }
}
