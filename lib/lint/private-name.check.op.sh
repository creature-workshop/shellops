#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/private_name.sh"

:<<'DOC'
The private-name check: one lint check plugin. See lib/lint/registry.sh for
what the roles mean.
DOC
@check.private-name() {
  @summary() {
    printf '%s\n' "A private name in a library file is fully qualified: the module path, then for a variable its function."
  }

  @languages() {
    @arr shell
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Begin a function or a constant with the directories under lib/ or" \
      "interpreter/ joined by __; api.sh is the module, not a segment. Begin" \
      "a function's variable with __<module>__<function>__, the function's" \
      "own name without the module's spelling, and a plugin role's with" \
      "__<plugin>_<role>__. A caller outside the module uses the public name." \
      "Mark a line the rule does not fit with '# private-name-check: allow'" \
      "and say why."
  }

  @run() {
    lint__private_name "$@"
  }
}
