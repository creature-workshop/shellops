#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/decisions/form.sh"

:<<'DOC'
The adr-number-width check: one lint check plugin. See
lib/lint/registry.sh for what the roles mean, and lib/lint/decisions/form.sh
for the one-page form and how a repository asks for it.
DOC
@check.adr-number-width() {
  @summary() {
    printf '%s\n' "A one-page ADR's number is padded to the same width as every other record's: six digits unless lint.json says otherwise."
  }

  @languages() {
    @arr markdown
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Rename the record so its number carries zeros in front up to the width, as in" \
      "adrs/000007-fragments/adr.md. The title and every citation keep the plain number, ADR.7."
  }

  @run() {
    lint__decisions__form__number_width "$@"
  }
}
