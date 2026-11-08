#!/usr/bin/env bash

:<<'DOC'
A minimal profiler plugin the registry tests load from a copied-in path.
DOC
@profile.demo() {
  @summary() {
    printf 'A demo.\n'
  }

  @needs() {
    @arr __profile_demo__out
    println "$__profile_demo__out"
  }

  @run() {
    printf 'ran\n' > "$1"
  }

  @report() {
    cat "$1"
  }

  @totals() {
    @obj __profile_demo__out '.ran' 1
    println "$__profile_demo__out"
  }
}
