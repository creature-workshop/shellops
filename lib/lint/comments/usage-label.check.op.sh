#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/comments/api.sh"

:<<'DOC'
The usage-label check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.usage-label() {
  @summary() {
    printf '%s\n' "An entrypoint's usage heredoc opens on HELP, and HELP names nothing else."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Open the heredoc assigned to USAGE on HELP (USAGE=\"\$(cat <<HELP ... HELP)\")," \
      "and give any other heredoc a different terminator."
  }

  @run() {
    comment_lint_usage_label "$@"
  }
}
