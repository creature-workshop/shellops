#!/usr/bin/env bash

:<<'DOC'
A ladder whose targets are deployments, not branches: an rc tag points at a
staging datacenter and a stable one at production, each target carrying the
datacenter and the platform the deployment needs. The tests load it from a
copied-in path to show the kind carries any shape of target.
DOC
@promotion.cloud() {
  @summary() {
    printf 'rc, stable; staging and production datacenters.\n'
  }

  @targets() {
    case "$1" in
      rc)     @obj '.staging'    "$(@obj '.datacenter' us-east-2 '.platform' aws)" ;;
      stable) @obj '.production' "$(@obj '.datacenter' fra1 '.platform' digitalocean)" ;;
      *)
        error "The cloud ladder climbs rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}
