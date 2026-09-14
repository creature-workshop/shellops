#!/usr/bin/env bash

:<<'DOC'
A three-rung ladder the tests load from a copied-in path: dev straight to rc,
then stable, an rc tag pointing at the preview branch and a stable one at
preview and released, at one site, internal.
DOC
@promotion.short() {
  @summary() {
    printf 'dev, rc, stable.\n'
  }

  @targets() {
    case "$1" in
      dev)    @obj ;;
      rc)     @obj '.internal' "$(@arr "$(__short_promotion__branch preview)")" ;;
      stable) @obj '.internal' "$(@arr "$(__short_promotion__branch preview)" "$(__short_promotion__branch released)")" ;;
      *)
        error "The short ladder climbs dev, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}

: <<'DOC'
The forge-branch target for <branch>.
DOC
__short_promotion__branch() {
  @obj '.kind' forge-branch '.branch' "$1"
}
