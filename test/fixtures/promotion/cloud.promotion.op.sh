#!/usr/bin/env bash

:<<'DOC'
A ladder whose targets are datacenters, not branches: an rc tag points at a
staging datacenter and a stable one at production, each target of the
datacenter kind (test/fixtures/targets), and each site carrying who approves
a deployment there. The tests load it from a copied-in path to show the kind
carries targets of any kind and sites of any shape.
DOC
@promotion.cloud() {
  @summary() {
    printf 'rc, stable; staging and production datacenters.\n'
  }

  @sites() {
    @obj \
      '.staging'    "$(@obj '.approvers' "$(@arr sre)")" \
      '.production' "$(@obj '.approvers' "$(@arr sre cto)")"
  }

  @targets() {
    case "$1" in
      rc)     @obj '.staging'    "$(@arr "$(@obj '.kind' datacenter '.datacenter' us-east-2 '.platform' aws)")" ;;
      stable) @obj '.production' "$(@arr "$(@obj '.kind' datacenter '.datacenter' fra1 '.platform' digitalocean)")" ;;
      *)
        error "The cloud ladder climbs rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}
