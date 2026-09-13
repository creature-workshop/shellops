#!/usr/bin/env bash

:<<'DOC'
A three-rung ladder the tests load from a copied-in path: dev straight to rc,
then stable, moving preview and released at one site, box.
DOC
@ladder.short() {
  @summary() {
    printf 'dev, rc, stable.\n'
  }

  @rungs() {
    @arr dev rc stable
  }

  @branches() {
    case "$1:$2" in
      box:rc)     @arr preview ;;
      box:stable) @arr preview released ;;
      *)          @arr ;;
    esac
  }
}
