#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/promotion/api.sh" \
  "$SHELLOPS_DIR/lib/targets/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
On release, a site is reached. Given a site and a version, this finds the tag
that records the version, asks the promotion ladder the manifest declares
which targets a tag at that rung points to at the site, and reaches each one
with the tag's commit through the target kind, in the ladder's order (ADR
000020).
DOC

: <<'DOC'
Reaches every target at <site> that the tag recording <version> points to on
the promotion ladder the manifest declares, in the order the ladder gives; a refused
target stops the ones after it. Non-zero when no tag records the version,
the ladder does not climb the version's rung, or a target is refused.

Usage: release_reach <site> <version>
DOC
release_reach() {
  __release_reach__site="$1"

  __release_reach__tag="$(tag_for_version "$2")"
  if ! @defined "$__release_reach__tag"; then
    error "release: no tag records ${2}."
    return 1
  fi
  __release_reach__commit="$(git rev-parse --verify --quiet "${__release_reach__tag}^{commit}")" || return 1

  __release_reach__ladder="$(manifest_get promotion)" || return 1
  __release_reach__rung="$(promotion_rung_of_version "$2")" || return 1
  __release_reach__targets="$(promotion_targets_at "$__release_reach__ladder" "$__release_reach__rung" "$__release_reach__site")" || return 1

  if [ "$(@len "$__release_reach__targets")" -eq 0 ]; then
    log "A ${__release_reach__rung} tag reaches nothing at ${__release_reach__site}."
    return 0
  fi

  log "A ${__release_reach__rung} tag reaches $(@len "$__release_reach__targets") target(s) at ${__release_reach__site} with ${__release_reach__commit}."
  targets_reach_all "$__release_reach__targets" "$__release_reach__commit"
}
