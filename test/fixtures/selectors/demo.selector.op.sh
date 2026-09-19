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
    @obj '.tests' "$(@obj)" '.claimed' "$(@arr)" '.unclaimed' "$1"
  }
}
