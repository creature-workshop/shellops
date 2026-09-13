#!/usr/bin/env bash

:<<'DOC'
A three-rung ladder the tests load from a copied-in path: dev straight to rc,
then stable, an rc tag pointing at preview and a stable one at preview and
released, at one site, internal.
DOC
@promotion.short() {
  @summary() {
    printf 'dev, rc, stable.\n'
  }

  @targets() {
    case "$1" in
      dev)    @obj ;;
      rc)     @obj '.internal' "$(@arr preview)" ;;
      stable) @obj '.internal' "$(@arr preview released)" ;;
      *)
        error "The short ladder climbs dev, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}
