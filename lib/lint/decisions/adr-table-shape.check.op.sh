#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/decisions/_tables.sh"

:<<'DOC'
The adr-table-shape check: one lint check plugin. See
lib/lint/registry.sh for what the roles mean, and lib/lint/decisions/_tables.sh
for what a one-page ADR's table file is.
DOC
@check.adr-table-shape() {
  @summary() {
    printf '%s\n' "A one-page ADR's table file opens on an H1, the table's title, then a summary of a quarter to half of the page, then a Glossary section, then one table."
  }

  @languages() {
    @arr markdown
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Give the file the table's title as its H1, say above the table why it matters within" \
      "a quarter to half of the page, and under a \"## Glossary\" heading say what each column" \
      "means and what one row is; the table comes last, and it is the only one."
  }

  @run() {
    lint__decisions__tables__shape "$@"
  }
}
