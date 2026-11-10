#!/usr/bin/env bash

:<<'DOC'
A selector whose confidence is no word of the set, which the kind refuses.
DOC
@selector.untrusted() {
  @confidence() {
    printf 'guesswork\n'
  }

  @select() {
    @obj __selector_untrusted__obj_1
    @arr __selector_untrusted__arr_2
    @obj __selector_untrusted__out '.tests' "$__selector_untrusted__obj_1" '.claimed' "$__selector_untrusted__arr_2" '.unclaimed' "$1"
    println "$__selector_untrusted__out"
  }
}
