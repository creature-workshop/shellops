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
    @arr __promotion_cloud__arr_1 sre
    @obj __promotion_cloud__obj_2 '.approvers' "$__promotion_cloud__arr_1" '.datacenter' us-east-2 '.platform' aws
    @arr __promotion_cloud__arr_3 sre cto
    @obj __promotion_cloud__obj_4 '.approvers' "$__promotion_cloud__arr_3" '.datacenter' fra1 '.platform' digitalocean
    @obj __promotion_cloud__out \
      '.staging'    "$__promotion_cloud__obj_2" \
      '.production' "$__promotion_cloud__obj_4"
    println "$__promotion_cloud__out"
  }

  @targets() {
    case "$1" in
      rc)     @arr __promotion_cloud__out staging; println "$__promotion_cloud__out" ;;
      stable) @arr __promotion_cloud__out production; println "$__promotion_cloud__out" ;;
      *)
        error "The cloud ladder climbs rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}
