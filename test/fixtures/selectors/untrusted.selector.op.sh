#!/usr/bin/env bash

:<<'DOC'
A selector whose confidence is no word of the set, which the kind refuses.
DOC
@selector.untrusted() {
  @confidence() {
    printf 'guesswork\n'
  }

  @select() {
    @obj __selector_untrusted__no_tests
    @arr __selector_untrusted__no_claimed
    @obj __selector_untrusted__out '.tests' "$__selector_untrusted__no_tests" '.claimed' "$__selector_untrusted__no_claimed" '.unclaimed' "$1"
    println "$__selector_untrusted__out"
  }
}
