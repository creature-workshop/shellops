#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/api.sh"

:<<'DOC'
The awk-early-exit check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.awk-early-exit() {
  @summary() {
    printf '%s\n' "An awk program reads its input to the end before it exits with an answer, so the writer on its pipe is never cut off."
  }

  @languages() {
    @arr awk
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Record the answer in a variable, skip the remaining lines with a first" \
      "rule such as 'decided { next }', and exit from END. A reader that exits" \
      "early kills a writer still writing, and under pipefail the pipeline" \
      "fails with 141 now and then. An error exit, 'exit 3', is left alone. Mark" \
      "a program that never reads a pipe with '# early-exit-check: allow' and" \
      "say why."
  }

  @run() {
    lint__awk_early_exit "$@"
  }
}
