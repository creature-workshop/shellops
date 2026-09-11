#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/api.sh"

:<<'DOC'
The awk-style check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.awk-style() {
  @summary() {
    printf '%s\n' "awk control-flow bodies are braced and function locals are unpassed __ parameters."
  }

  @languages() {
    @arr awk
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Brace every if, else, for and while body, and declare a function's locals" \
      "as trailing parameters no caller passes, prefixed __. Pattern-action rules" \
      "are already braced; fence and container state stays global."
  }

  @run() {
    lint_awk_style "$@"
  }
}
