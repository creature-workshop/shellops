#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/promotion/api.sh" \
  "$SHELLOPS_DIR/lib/sites/api.sh" \
  "$SHELLOPS_DIR/lib/targets/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
On release, a deployment site is reached. Given a site and a version, this
finds the tag that records the version and asks the promotion ladder which
targets a tag at that rung points to at the site. Then the site is reached
with the tag's commit the way its kind says (lib/sites/api.sh), with those
targets following; a site of no kind has its targets reached as the ladder
wrote them (ADRs 000020, 000026 and 000027). A promotion reaches every site
the rung points at. So the tag, and the branches that follow it, land
wherever the rung reaches and nowhere else.
MODULE

: <<'PUB_FUN'
Reaches every deployment site a tag at <version>'s rung points at, in the
ladder's order. A refused site stops the ones after it. Non-zero when the
ladder does not climb the rung, or a site is refused (releases__release_reach says
how).

Usage: releases__release_promote <version>
PUB_FUN
releases__release_promote() {
  __releases__release_promote__ladder="$(manifest__get promotion)" || return 1
  __releases__release_promote__rung="$(promotion__rung_of_version "$1")" || return 1
  __releases__release_promote__sites="$(promotion__rung_sites "$__releases__release_promote__ladder" "$__releases__release_promote__rung")" || return 1

  if @empty "$__releases__release_promote__sites"; then
    log "A ${__releases__release_promote__rung} tag reaches no site."
    return 0
  fi

  log "A ${__releases__release_promote__rung} tag reaches $(@join "$__releases__release_promote__sites" ", ")."
  __releases__release_promote__refused="$(@any __releases__reach__site_refused "$__releases__release_promote__sites" "$1")"

  @is_false "$__releases__release_promote__refused"
}

: <<'FUN'
True when reaching the wrapped <site> for <version> was refused, false when
it went through: releases__release_reach the other way up, so a walk over the sites
stops at the first refusal.

  $1 site   $2 version
FUN
__releases__reach__site_refused() {
  ! releases__release_reach "$(@unwrap "$1")" "$2"
}

: <<'PUB_FUN'
Reaches the deployment site <site> for <version>. The tag that records the
version names the rung, and the ladder says which targets that rung points
to at the site. A site with a kind is reached the way that kind says, the
targets following; a site with none has its targets reached as the ladder
wrote them. Non-zero when no tag records the version, the ladder does not
climb its rung, or the site or a target is refused.

Usage: releases__release_reach <site> <version>
PUB_FUN
releases__release_reach() {
  __releases__release_reach__site="$1"

  __releases__release_reach__tag="$(versions__tag_for_version "$2")"
  if ! @defined "$__releases__release_reach__tag"; then
    error "release: no tag records ${2}."
    return 1
  fi
  __releases__release_reach__commit="$(git rev-parse --verify --quiet "${__releases__release_reach__tag}^{commit}")" || return 1

  __releases__release_reach__ladder="$(manifest__get promotion)" || return 1
  __releases__release_reach__rung="$(promotion__rung_of_version "$2")" || return 1
  __releases__release_reach__targets="$(promotion__targets_at "$__releases__release_reach__ladder" "$__releases__release_reach__rung" "$__releases__release_reach__site")" || return 1

  if @empty "$__releases__release_reach__targets"; then
    log "A ${__releases__release_reach__rung} tag reaches nothing at ${__releases__release_reach__site}."
    return 0
  fi

  log "A ${__releases__release_reach__rung} tag reaches $(@len "$__releases__release_reach__targets") target(s) at ${__releases__release_reach__site} with ${__releases__release_reach__commit}."
  __releases__release_reach__value="$(promotion__site "$__releases__release_reach__ladder" "$__releases__release_reach__site")" || return 1

  if @is_false "$(sites__is_kinded "$__releases__release_reach__value")"; then
    targets__reach_all "$__releases__release_reach__targets" "$__releases__release_reach__commit"
    return
  fi

  sites__reach "$__releases__release_reach__site" "$__releases__release_reach__value" "$__releases__release_reach__tag" "$__releases__release_reach__commit" "$__releases__release_reach__targets"
}
