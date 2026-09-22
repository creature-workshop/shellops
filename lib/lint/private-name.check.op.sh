#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/private_name.sh"

:<<'DOC'
The private-name check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.private-name() {
  @summary() {
    printf '%s\n' "A private name in a library file begins with that file's module path."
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
      "__. A caller outside the module uses the public name. A plugin role's" \
      "bindings stay __<plugin>_<role>__, the prefix the interpreter re-homes" \
      "the role to. Mark a line the rule does not fit with" \
      "'# private-name-check: allow' and say why."
  }

  @run() {
    lint__private_name "$@"
  }
}
