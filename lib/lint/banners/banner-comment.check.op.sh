#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/banners/api.sh"

:<<'DOC'
The banner-comment check: one lint check plugin. See lib/lint/registry.sh
for what the roles mean. A banner is a banner in a test file too, so tests
are in scope.
DOC
@check.banner-comment() {
  @summary() {
    printf '%s\n' "No divider or free-floating banner comments; a section boundary becomes its own file."
  }

  @languages() {
    @arr shell awk jq
  }

  @scopes() {
    @arr code tests
  }

  @run() {
    banner_lint_no_banner_comment "$@"
  }
}
