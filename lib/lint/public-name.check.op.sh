#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/public_name.sh"

:<<'DOC'
The public-name check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.public-name() {
  @summary() {
    printf '%s\n' "A public name in a library file begins with that file's module path."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Begin the name with the directories under lib/ or interpreter/ joined by" \
      "__; api.sh is the module, not a segment. A name that begins with __ is" \
      "private, and one that begins with @ is a role. Mark a line the rule does" \
      "not fit with '# public-name-check: allow' and say why."
  }

  @run() {
    lint__public_name "$@"
  }
}
