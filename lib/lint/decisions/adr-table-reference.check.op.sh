#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/decisions/_tables.sh"

:<<'DOC'
The adr-table-reference check: one lint check plugin. See
lib/lint/registry.sh for what the roles mean, and lib/lint/decisions/_tables.sh
for what a one-page ADR's table file is.
DOC
@check.adr-table-reference() {
  @summary() {
    printf '%s\n' "A one-page ADR references every table file beside it as [Table <k>: <title>](tables/<name>.md), and keeps no table in a fenced block."
  }

  @languages() {
    @arr markdown
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Link each table from the record's prose with the text \"Table <k>: \" and the file's H1," \
      "numbered from 1 within the record; a table in a fenced block moves to tables/<name>.md."
  }

  @run() {
    lint__decisions__tables__reference "$@"
  }
}
