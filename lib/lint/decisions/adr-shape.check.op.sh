#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/decisions/form.sh"

:<<'DOC'
The adr-shape check: one lint check plugin. See
lib/lint/registry.sh for what the roles mean, and lib/lint/decisions/form.sh
for the one-page form and how a repository asks for it.
DOC
@check.adr-shape() {
  @summary() {
    printf '%s\n' "A one-page ADR opens on the title carrying its own number, has Status, Date and Merge request header lines, and the sections Context, Decision, Consequences in that order."
  }

  @languages() {
    @arr markdown
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Start from the repository's ADR template: the title is \"# ADR.<n>: <the decision>\" with" \
      "the record's number and no leading zeros, then the header lines, then the three sections."
  }

  @run() {
    lint__decisions__form__shape "$@"
  }
}
