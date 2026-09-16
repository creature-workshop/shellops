#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/sites/forges.sh"

:<<'DOC'
The forges site: a set of forges that show the same rung, each reached by a
remote and, for a copy on another host, told to the clone with its host,
namespace and token. A candidate is staged by pushing it to each forge's
candidate branch and proven by each forge's own run of it; a tag reaches
the site by being pushed to each forge, and the rung's branches there
follow it. lib/sites/forges.sh says what a forge entry carries. See
lib/sites/api.sh for what the roles mean.
DOC
@site.forges() {
  @summary() {
    printf '%s\n' "A set of forges: a candidate runs on each, and a tag lands on each."
  }

  @stage() {
    __sites__forges__stage "$1" "$2" "$3"
  }

  @prove() {
    __sites__forges__prove "$1" "$2" "$3"
  }

  @reach() {
    __sites__forges__reach "$1" "$2" "$3" "$4" "$5"
  }
}
