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

  @hint() {
    printf '%s\n' \
      "Split the concern the banner names into its own file (banners-mean-split);" \
      "a comment must document the code directly beneath it, or fold what it" \
      "says into the file's doc comment. If the line is load-bearing data," \
      "mark it with '# banner-lint: allow' and explain why."
  }

  @run() {
    lint__banners__banner_lint_no_banner_comment "$@"
  }
}
