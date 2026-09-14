#!/usr/bin/env bash

:<<'DOC'
A target of another kind than a branch, for the tests to load from a
copied-in path: a datacenter on a platform, reached by a deployment the log
records. A target without a datacenter cannot be reached.
DOC
@target.datacenter() {
  @summary() {
    printf 'A datacenter on a platform, deployed to.\n'
  }

  @reach() {
    if ! @defined "$(@get "$1" '.datacenter' '')"; then
      error "datacenter: a target names its datacenter, and this one does not: $1"
      return 1
    fi

    log "Deployed $2 to $(@get "$1" '.datacenter') on $(@get "$1" '.platform')."
  }
}
