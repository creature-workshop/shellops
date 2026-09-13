#!/usr/bin/env bash

:<<'DOC'
The default ladder: dev, alpha, beta, rc and stable, and what a tag at each
points to at its three sites, internal, staging and public, the forge sets
shellops itself promotes across, a target being the branches there that move
to the tag, in the order they move: ADR 000020's table. See
lib/promotion/api.sh for what the roles mean.
DOC
@promotion.default() {
  @summary() {
    printf '%s\n' "dev, alpha, beta, rc, stable; ADR 000020's table at the internal, staging and public forges."
  }

  @targets() {
    case "$1" in
      dev|alpha) @obj ;;
      beta)      __promotion_default__beta ;;
      rc)        __promotion_default__rc ;;
      stable)    __promotion_default__stable ;;
      *)
        error "The default ladder climbs dev, alpha, beta, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}

: <<'DOC'
A beta tag points at staging on the internal forges and main on the staging
ones.
DOC
__promotion_default__beta() {
  @obj \
    '.internal' "$(@arr staging)" \
    '.staging' "$(@arr main)"
}

: <<'DOC'
An rc tag points at staging and preview on the internal forges, main on the
staging ones and preview on the public ones.
DOC
__promotion_default__rc() {
  @obj \
    '.internal' "$(@arr staging preview)" \
    '.staging' "$(@arr main)" \
    '.public'  "$(@arr preview)"
}

: <<'DOC'
A stable tag points at every branch: staging, preview and released on the
internal forges, main on the staging ones, preview and main on the public
ones.
DOC
__promotion_default__stable() {
  @obj \
    '.internal' "$(@arr staging preview released)" \
    '.staging' "$(@arr main)" \
    '.public'  "$(@arr preview main)"
}
