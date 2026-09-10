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

  @run() {
    lint_awk_style "$@"
  }
}
