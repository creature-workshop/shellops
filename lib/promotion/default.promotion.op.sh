#!/usr/bin/env bash

:<<'DOC'
The default ladder: dev, alpha, beta, rc and stable, at one site, forge, the
repository's own forge, reached as origin. A target is a forge-branch, a
branch there that moves to the tag: staging from beta, preview from rc,
released at stable, in the order they move. A dev or alpha tag moves
nothing. See lib/promotion/api.sh for what the roles mean and
lib/sites/forges.sh for what a forges site carries.
DOC
@promotion.default() {
  @summary() {
    printf '%s\n' "dev, alpha, beta, rc, stable; staging, preview and released on the repository's own forge."
  }

  @sites() {
    @obj '.forge' "$(@obj '.kind' forges '.forges' "$(@arr "$(@obj '.remote' origin)")")"
  }

  @targets() {
    case "$1" in
      dev|alpha) @obj ;;
      beta)      __promotion__default__beta ;;
      rc)        __promotion__default__rc ;;
      stable)    __promotion__default__stable ;;
      *)
        error "The default ladder climbs dev, alpha, beta, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}

: <<'FUN'
A beta tag points at staging.
FUN
__promotion__default__beta() {
  @obj '.forge' "$(__promotion__default__branches staging)"
}

: <<'FUN'
An rc tag points at staging and preview.
FUN
__promotion__default__rc() {
  @obj '.forge' "$(__promotion__default__branches staging preview)"
}

: <<'FUN'
A stable tag points at staging, preview and released.
FUN
__promotion__default__stable() {
  @obj '.forge' "$(__promotion__default__branches staging preview released)"
}

: <<'FUN'
Prints the forge-branch targets for the branches named, in that order.

  __promotion__default__branches staging preview  ->  [{"kind": "forge-branch", "branch": "staging"}, {"kind": "forge-branch", "branch": "preview"}]
FUN
__promotion__default__branches() {
  @map __promotion__default__branch "$(@arr "$@")"
}

: <<'FUN'
@map callback: the forge-branch target for the wrapped branch <name>.
FUN
__promotion__default__branch() {
  @obj '.kind' forge-branch '.branch' "$(@unwrap "$1")"
}
