#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/comments/api.sh"

:<<'DOC'
The file-label check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.file-label() {
  @summary() {
    printf '%s\n' "A library file's doc opens on MODULE when consumers import it and FRAGMENT when only its module does, and a fragment is imported by its module alone."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Open the file doc on MODULE when a file outside its directory imports it," \
      "FRAGMENT otherwise; use neither label on any other block. Import a" \
      "fragment only from its own directory, or make it a MODULE."
  }

  @run() {
    lint__comments__comment_lint_file_label "$@"
  }
}
