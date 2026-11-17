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
    if @get __site_environment__environment "$2" '.environment' ''; ! @defined "$__site_environment__environment"; then
      error "environment: a site names its environment, and this one does not: $2"
      return 1
    fi

    @get __site_environment__commit "$3" '.commit'
    @get __site_environment__tag "$3" '.tag'
    log "Deployed $__site_environment__commit ($__site_environment__tag) at $1 in $__site_environment__environment."
  }
}
