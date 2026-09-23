#!/usr/bin/env bash

:<<'DOC'
A site of another kind than a set of forges, for the tests to load from a
copied-in path: a deployment in an environment that proves a candidate with
its own checks. Staging and reaching are logged; the checks always pass. A
site without an environment cannot be staged.
DOC
@site.deployment() {
  @summary() {
    printf 'A deployment in an environment, proven by its own checks.\n'
  }

  @stage() {
    if ! @defined "$(@get "$2" '.environment' '')"; then
      error "deployment: a site names its environment, and this one does not: $2"
      return 1
    fi

    log "Staged $3 at $1 in $(@get "$2" '.environment')."
  }

  @prove() {
    @arr "$(@obj '.name' "$(@get "$2" '.environment')" '.state' success '.url' "https://checks/$3")"
  }

  @reach() {
    log "Deployed $4 ($3) at $1 in $(@get "$2" '.environment')."
    targets__reach_all "$5" "$4"
  }
}
