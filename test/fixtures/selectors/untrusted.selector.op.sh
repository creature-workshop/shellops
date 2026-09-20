#!/usr/bin/env bash

:<<'DOC'
A selector whose confidence is no word of the set, which the kind refuses.
DOC
@selector.untrusted() {
  @confidence() {
    printf 'guesswork\n'
  }

  @select() {
    @obj '.tests' "$(@obj)" '.claimed' "$(@arr)" '.unclaimed' "$1"
  }
}
