#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/decisions/form.sh"

:<<'DOC'
The adr-citations check: one lint check plugin. See
lib/lint/registry.sh for what the roles mean, and lib/lint/decisions/form.sh
for the one-page form and how a repository asks for it.
DOC
@check.adr-citations() {
  @summary() {
    printf '%s\n' "A one-page ADR cites another decision record as a link whose text is ADR.<n>@<repository>."
  }

  @languages() {
    @arr markdown
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Write the citation as [ADR.<n>@<repository>](<where the record is>), with no leading" \
      "zeros; a citation inside a fenced example is left alone."
  }

  @run() {
    lint__decisions__form__citations "$@"
  }
}
