#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/naming/check.sh"

:<<'DOC'
The digit-name check: one lint check plugin. See shell-lint's
shell/lint/registry.sh for what the methods mean.
DOC
@check.digit-name() {
  @summary() {
    println "A variable or a register is named without a digit."
  }

  @languages() {
    @arr __naming__digit_name__languages shell
    println "$__naming__digit_name__languages"
  }

  @scopes() {
    @arr __naming__digit_name__scopes code
    println "$__naming__digit_name__scopes"
  }

  @hint() {
    printf '%s\n' \
      "Name the variable for what it holds. A counter, such as a trailing" \
      "number, is the name this check refuses." \
      "A name that needs its digit, an architecture or a version, keeps" \
      "'# digit-name-check: allow' on the line or within the three lines" \
      "above it, and says why."
  }

  @run() {
    naming__check__no_digit "$@"
  }
}
