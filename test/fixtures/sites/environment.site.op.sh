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
    if @get __site_environment__get_1 "$2" '.environment' ''; ! @defined "$__site_environment__get_1"; then
      error "environment: a site names its environment, and this one does not: $2"
      return 1
    fi

    @get __site_environment__get_2 "$3" '.commit'
    @get __site_environment__get_3 "$3" '.tag'
    @get __site_environment__get_4 "$2" '.environment'
    log "Deployed $__site_environment__get_2 ($__site_environment__get_3) at $1 in $__site_environment__get_4."
  }
}
