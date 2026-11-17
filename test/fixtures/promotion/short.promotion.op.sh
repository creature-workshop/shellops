#!/usr/bin/env bash

:<<'DOC'
A three-rung ladder the tests load from a copied-in path: dev straight to rc,
then stable, an rc tag put at the preview branch and a stable one at preview
and released, both branches of origin, each site carrying its repository.
DOC
@promotion.short() {
  @summary() {
    printf 'dev, rc, stable.\n'
  }

  @sites() {
    @obj __promotion_short__out \
      '.preview'  "$(__short_promotion__branch preview)" \
      '.released' "$(__short_promotion__branch released)"
    println "$__promotion_short__out"
  }

  @targets() {
    case "$1" in
      dev)    @arr __promotion_short__out; println "$__promotion_short__out" ;;
      rc)     @arr __promotion_short__out preview; println "$__promotion_short__out" ;;
      stable) @arr __promotion_short__out preview released; println "$__promotion_short__out" ;;
      *)
        error "The short ladder climbs dev, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}

: <<'DOC'
The branch site for <branch> on origin, its repository carried as a struct.
DOC
__short_promotion__branch() {
  @obj __short_promotion__branch__repository '.kind' worktree '.remote' origin
  @obj __short_promotion__branch__out '.kind' branch '.branch' "$1" '.repository' "$__short_promotion__branch__repository"
  println "$__short_promotion__branch__out"
}
