#!/usr/bin/env bash

:<<'DOC'
A minimal selector the kind's tests load from a copied-in root: it claims
nothing and selects nothing, as a prior.
DOC
@selector.demo() {
  @confidence() {
    printf 'prior\n'
  }

  @select() {
    @obj __selector_demo__no_tests
    @arr __selector_demo__no_claimed
    @obj __selector_demo__out '.tests' "$__selector_demo__no_tests" '.claimed' "$__selector_demo__no_claimed" '.unclaimed' "$1"
    println "$__selector_demo__out"
  }
}
