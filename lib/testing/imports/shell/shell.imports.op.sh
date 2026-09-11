#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
The import provider for plain shell: a file is loaded by `.` or `source`, and
no variable stands for a root, so only a path written out in full resolves.
See lib/testing/imports/registry.sh for what the roles mean.
DOC
@imports.shell() {
  @language() {
    printf 'shell\n'
  }

  @words() {
    @arr . source
  }
}
