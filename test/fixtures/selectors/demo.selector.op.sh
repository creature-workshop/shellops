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
    @obj __selector_demo__obj_1
    @arr __selector_demo__arr_2
    @obj __selector_demo__out '.tests' "$__selector_demo__obj_1" '.claimed' "$__selector_demo__arr_2" '.unclaimed' "$1"
    println "$__selector_demo__out"
  }
}
