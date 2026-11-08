#!/usr/bin/env bash

:<<'DOC'
A ladder the tests load from a copied-in path whose rungs above dev earn
shellops' own certifications: alpha, beta and rc each earn the
certification of their name, and dev and stable none. It puts no tag at
any site: it is for proving a candidate, not for moving a branch.
DOC
@promotion.proving() {
  @summary() {
    printf 'dev, alpha, beta, rc, stable; alpha, beta and rc each earn the certification of their name.\n'
  }

  @sites() {
    @obj
  }

  @targets() {
    case "$1" in
      dev|alpha|beta|rc|stable) @arr ;;
      *)
        error "The proving ladder climbs dev, alpha, beta, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }

  @certifies() {
    case "$1" in
      dev|stable)    @arr ;;
      alpha|beta|rc) @arr "$1" ;;
      *)
        error "The proving ladder climbs dev, alpha, beta, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}
