#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/targets/forge-branch.sh"

:<<'DOC'
The forge-branch target: a branch on a forge that names a rung and moves to
the commit that earned it (ADR 000020). A target carries `.branch`, and
`.remote` when the forge is not origin. See lib/targets/api.sh for what the
roles mean.
DOC
@target.forge-branch() {
  @summary() {
    printf '%s\n' "A branch on a forge, force-moved to the commit under the provenance rule."
  }

  @reach() {
    __targets__forge_branch__reach "$1" "$2"
  }
}
