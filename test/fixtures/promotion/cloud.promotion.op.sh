#!/usr/bin/env bash

:<<'DOC'
A ladder whose sites are datacenters, not branches: an rc tag is put at a
staging datacenter and a stable one at production, each site carrying who
approves a deployment there and naming no kind. The tests load it from a
copied-in path to show the kind carries sites of any shape.
DOC
@promotion.cloud() {
  @summary() {
    printf 'rc, stable; staging and production datacenters.\n'
  }

  @sites() {
    @obj \
      '.staging'    "$(@obj '.approvers' "$(@arr sre)" '.datacenter' us-east-2 '.platform' aws)" \
      '.production' "$(@obj '.approvers' "$(@arr sre cto)" '.datacenter' fra1 '.platform' digitalocean)"
  }

  @targets() {
    case "$1" in
      rc)     @arr staging ;;
      stable) @arr production ;;
      *)
        error "The cloud ladder climbs rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}
