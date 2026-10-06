#!/usr/bin/env bash

:<<'DOC'
A site of another kind than a set of forges, for the tests to load from a
copied-in path: an environment a deployment puts a version in. Putting a
version is logged. A site naming no environment refuses the version.
DOC
@site.environment() {
  @summary() {
    printf 'An environment a deployment puts a version in.\n'
  }

  @put() {
    if ! @defined "$(@get "$2" '.environment' '')"; then
      error "environment: a site names its environment, and this one does not: $2"
      return 1
    fi

    log "Deployed $(@get "$3" '.commit') ($(@get "$3" '.tag')) at $1 in $(@get "$2" '.environment')."
  }
}
