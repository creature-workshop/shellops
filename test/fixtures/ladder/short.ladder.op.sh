#!/usr/bin/env bash

:<<'DOC'
A three-rung ladder the tests load from a copied-in path: dev straight to rc,
then stable, with preview showing rc and up and released showing stable, at
one site, box.
DOC
@ladder.short() {
  @summary() {
    printf 'dev, rc, stable.\n'
  }

  @rungs() {
    @arr dev rc stable
  }

  @branches() {
    case "$1" in
      box) @obj '.preview' rc '.released' stable ;;
      *)   @obj ;;
    esac
  }
}
