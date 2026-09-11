#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/imports/shell/shell.imports.op.sh"

:<<'DOC'
The import provider for shellops, the shell dialect this library is written
in. `import` is a loop over `.`, so the dialect adds one word to plain
shell's and one root, SHELLOPS_DIR, the directory nearly every import is
written under. Registering it replaces the plain shell provider for shell
files. See lib/testing/imports/registry.sh for what the roles mean.

`import_glob` loads whatever a find matches when it runs, which no static
read can name, so those loads stay invisible here.
DOC
@imports.shellops() {
  @language() {
    printf 'shell\n'
  }

  @extends() {
    printf 'shell\n'
  }

  @words() {
    @push "$(shell_words)" import
  }

  @roots() {
    @obj '.SHELLOPS_DIR' "$SHELLOPS_DIR"
  }
}
