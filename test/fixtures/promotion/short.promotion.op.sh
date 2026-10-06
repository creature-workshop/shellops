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
    @obj \
      '.preview'  "$(__short_promotion__branch preview)" \
      '.released' "$(__short_promotion__branch released)"
  }

  @targets() {
    case "$1" in
      dev)    @arr ;;
      rc)     @arr preview ;;
      stable) @arr preview released ;;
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
  @obj '.kind' branch '.branch' "$1" '.repository' "$(@obj '.kind' worktree '.remote' origin)"
}
