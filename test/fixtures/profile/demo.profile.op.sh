#!/usr/bin/env bash

:<<'DOC'
A minimal profiler plugin the registry tests load from a copied-in path.
DOC
@profile.demo() {
  @summary() {
    printf 'A demo.\n'
  }

  @needs() {
    @arr
  }

  @run() {
    printf 'ran\n' > "$1"
  }

  @report() {
    cat "$1"
  }

  @totals() {
    @obj '.ran' 1
  }
}
