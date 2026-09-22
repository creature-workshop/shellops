#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/promotion/api.sh" \
  "$SHELLOPS_DIR/lib/sites/api.sh"

: <<'MODULE'
A rung is earned before its tag is minted (ADR 000025). Before a promotion
tags a merge, the merge is staged at every deployment site the rung
reaches, each site proves it its own way, and every verdict must be green.

What staging and proving mean is the site's kind's to say
(lib/sites/api.sh): a forges site pushes the merge to each of its forges'
candidate branch and waits for each forge's run of it. A site that names no
kind proves nothing. A stable version is never a candidate: the rc below it
stands for it, under the review that gates stable (ADR 000025).
MODULE

# CONST: The rung a clean version sits on, the versions library's word for it.
__releases__candidate__STABLE="stable"

# CONST: The verdict recorded for a site that could not be asked at all.
__releases__candidate__UNANSWERED="unanswered"

: <<'PUB_FUN'
Proves <sha> as the candidate for <version>. The commit is staged at every
deployment site the version's rung reaches; then each site's verdicts are
waited for. When there is nothing to prove, no version planned, a stable
version, or a rung that reaches no site that proves a candidate, it says so
and succeeds. Non-zero when the ladder does not climb the rung, a site cannot
be staged, or any verdict is not green, naming each that was not.

Usage: releases__release_candidate <sha> <version>
PUB_FUN
releases__release_candidate() {
  __releases__release_candidate__sites="$(__releases__candidate__sites_to_prove "$2")" || return 1

  if @empty "$__releases__release_candidate__sites"; then
    return 0
  fi

  log "Proving ${1} as the candidate for ${2} at $(@len "$__releases__release_candidate__sites") deployment site(s)."
  __releases__candidate__stage_all "$__releases__release_candidate__sites" "$1" || return 1

  __releases__release_candidate__verdicts="$(__releases__candidate__verdicts "$__releases__release_candidate__sites" "$1")"
  __releases__candidate__verdict "$__releases__release_candidate__verdicts" "$1" "$2"
}

: <<'FUN'
Prints the deployment sites a candidate for <version> is proven at, each
as {name, site} with the site as the ladder wrote it, in the ladder's
order; or an empty array when there is nothing to prove, saying why in the
log: no version was planned, the version is stable, or its rung reaches no
site that proves a candidate. Fails when the ladder does not climb the
version's rung.

  __releases__candidate__sites_to_prove 1.2.0-beta.1  ->  [{"name": "internal", "site": {"kind": "forges", ...}}, {"name": "staging", "site": {...}}]
  __releases__candidate__sites_to_prove 1.2.0         ->  []

Usage: __releases__candidate__sites_to_prove <version>
FUN
__releases__candidate__sites_to_prove() {
  if ! @defined "${1:-}"; then
    log "No version is planned, so there is no candidate to prove."
    @arr
    return 0
  fi

  __releases__candidate__sites_to_prove__ladder="$(manifest__get promotion)" || return 1
  __releases__candidate__sites_to_prove__rung="$(promotion__rung_of_version "$1")" || return 1

  if [ "$__releases__candidate__sites_to_prove__rung" = "$__releases__candidate__STABLE" ]; then
    log "A stable version is never a candidate: the rc below it stands for ${1} (ADR 000025)."
    @arr
    return 0
  fi

  __releases__candidate__sites_to_prove__names="$(promotion__rung_sites "$__releases__candidate__sites_to_prove__ladder" "$__releases__candidate__sites_to_prove__rung")" || return 1
  __releases__candidate__sites_to_prove__sites="$(@reduce __releases__candidate__collect_site "$__releases__candidate__sites_to_prove__names" "$(@arr)" "$__releases__candidate__sites_to_prove__ladder")"

  if @empty "$__releases__candidate__sites_to_prove__sites"; then
    log "Nothing to prove: the ${__releases__candidate__sites_to_prove__rung} rung reaches no deployment site that proves a candidate."
  fi

  printf '%s\n' "$__releases__candidate__sites_to_prove__sites"
}

: <<'FUN'
@reduce callback: <acc> with the site the wrapped <name> names on the
ladder <ladder> appended as {name, site}, when it names a kind; an inert
site is left out.

  $1 acc   $2 name   $3 ladder
FUN
__releases__candidate__collect_site() {
  __releases__candidate__collect_site__name="$(@unwrap "$2")"
  __releases__candidate__collect_site__site="$(promotion__site "$3" "$__releases__candidate__collect_site__name")" || return 1

  if @is_false "$(sites__is_kinded "$__releases__candidate__collect_site__site")"; then
    printf '%s\n' "$1"
    return 0
  fi

  @push "$1" "$(@obj '.name' "$__releases__candidate__collect_site__name" '.site' "$__releases__candidate__collect_site__site")"
}

: <<'FUN'
Stages <sha> at each of <sites>, in order. A site that cannot be staged
stops the sites after it. Non-zero when any could not be.

Usage: __releases__candidate__stage_all <sites> <sha>
FUN
__releases__candidate__stage_all() {
  __releases__candidate__stage_all__refused="$(@any __releases__candidate__stage_refused "$1" "$2")"

  @is_false "$__releases__candidate__stage_all__refused"
}

: <<'FUN'
True when staging <sha> at the wrapped <site> was refused, false when it
went through: sites__stage the other way up, so a walk over the sites stops
at the first refusal.

  $1 {name, site}   $2 sha
FUN
__releases__candidate__stage_refused() {
  ! sites__stage "$(@get "$1" '.name')" "$(@get "$1" '.site')" "$2"
}

: <<'FUN'
Prints every site's verdicts on <sha>, one per run each of <sites> made, as
a struct array of {site, name, state, url}. Every site is asked, whatever
the earlier ones answered; a site that could not be asked at all answers
one unanswered verdict.

  __releases__candidate__verdicts "$sites" abc123
    ->  [{"site": "staging", "name": "gitlab", "state": "success", "url": "https://gitlab.com/.../pipelines/1"}, ...]

Usage: __releases__candidate__verdicts <sites> <sha>
FUN
__releases__candidate__verdicts() {
  @reduce __releases__candidate__collect_verdicts "$1" "$(@arr)" "$2"
}

: <<'FUN'
@reduce callback: <acc> with the wrapped <site>'s verdicts on <sha>
appended, each carrying the site's name.

  $1 acc   $2 {name, site}   $3 sha
FUN
__releases__candidate__collect_verdicts() {
  __releases__candidate__collect_verdicts__name="$(@get "$2" '.name')"

  if ! __releases__candidate__collect_verdicts__verdicts="$(sites__prove "$__releases__candidate__collect_verdicts__name" "$(@get "$2" '.site')" "$3")"; then
    __releases__candidate__collect_verdicts__verdicts="$(@arr "$(@obj '.name' '' '.state' "$__releases__candidate__UNANSWERED" '.url' '')")"
  fi

  @concat "$1" "$(@map __releases__candidate__at_site "$__releases__candidate__collect_verdicts__verdicts" "$__releases__candidate__collect_verdicts__name")"
}

: <<'FUN'
@map callback: the verdict <element> carrying <site>.

  $1 element   $2 site
FUN
__releases__candidate__at_site() {
  @set "$1" '.site' "$2"
}

: <<'FUN'
Reads the verdict off <verdicts>, the runs of <sha> as the candidate for
<version>: no run anywhere, and nothing stands between the version and its
tag; green everywhere, and it may be tagged; red anywhere, and the call
fails naming each verdict that was not green.

Usage: __releases__candidate__verdict <verdicts> <sha> <version>
FUN
__releases__candidate__verdict() {
  if @empty "$1"; then
    log "No deployment site ran ${2}; nothing stands between ${3} and its tag."
    return 0
  fi

  __releases__candidate__verdict__red="$(@filter "$1" ".state != \"$forge__OUTCOME_SUCCESS\"")"

  if ! @empty "$__releases__candidate__verdict__red"; then
    error "release: ${2} is not proven as the candidate for ${3}; red: $(__releases__candidate__describe "$__releases__candidate__verdict__red")."
    return 1
  fi

  log "Every deployment site ran ${2} green; ${3} may be tagged."
}

: <<'FUN'
Prints the red verdicts <verdicts> as one line a reader can act on.

  __releases__candidate__describe '[{"site": "staging", "name": "github", "state": "failure", "url": "https://x/1"}]'
    ->  staging/github failure https://x/1
FUN
__releases__candidate__describe() {
  @join "$(@map __releases__candidate__describe_one "$1")" "; "
}

: <<'FUN'
@map callback: one red verdict <element> as its site, name, state and run.
FUN
__releases__candidate__describe_one() {
  printf '%s/%s %s %s\n' \
    "$(@get "$1" '.site' '')" \
    "$(@get "$1" '.name' '')" \
    "$(@get "$1" '.state' '')" \
    "$(@get "$1" '.url' '')"
}
