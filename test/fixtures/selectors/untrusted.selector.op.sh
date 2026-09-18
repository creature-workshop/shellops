#!/usr/bin/env bash

:<<'DOC'
A selector whose trust is no word of the set, which the kind refuses.
DOC
@selector.untrusted() {
  @trust() {
    printf 'gospel\n'
  }

  @select() {
    @obj '.tests' "$(@obj)" '.claimed' "$(@arr)" '.unclaimed' "$1"
  }
}
