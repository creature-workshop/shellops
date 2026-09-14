#!/usr/bin/env bash

:<<'DOC'
shellops's own ladder: dev, alpha, beta, rc and stable, and what a tag at
each points to at its three sites, internal, staging and public, the forge
sets shellops promotes across. A target is a forge-branch, a branch there
that moves to the tag, in the order they move: ADR 000020's table. A site is
made of the forges that show it, named by adaptor. See lib/promotion/api.sh
for what the roles mean.
DOC
@promotion.shellops() {
  @summary() {
    printf '%s\n' "dev, alpha, beta, rc, stable; ADR 000020's table at the internal, staging and public forges."
  }

  @sites() {
    __shellops_promotion__sites
  }

  @targets() {
    case "$1" in
      dev|alpha) @obj ;;
      beta)      __shellops_promotion__beta ;;
      rc)        __shellops_promotion__rc ;;
      stable)    __shellops_promotion__stable ;;
      *)
        error "The shellops ladder climbs dev, alpha, beta, rc and stable, not '$1'."
        return 1
        ;;
    esac
  }
}

: <<'DOC'
The three sites by the forges at each: the internal duo is the box's GitLab
and Forgejo, the staging and public duos are gitlab.com and github.com.
DOC
__shellops_promotion__sites() {
  __shellops_promotion__sites__internal="$(__shellops_promotion__forges gitlab forgejo)"
  __shellops_promotion__sites__hosted="$(__shellops_promotion__forges gitlab github)"

  @obj \
    '.internal' "$__shellops_promotion__sites__internal" \
    '.staging' "$__shellops_promotion__sites__hosted" \
    '.public'  "$__shellops_promotion__sites__hosted"
}

: <<'DOC'
Prints a site made of the forges named, as a struct.

  __shellops_promotion__forges gitlab forgejo  ->  {"forges": ["gitlab", "forgejo"]}
DOC
__shellops_promotion__forges() {
  @obj '.forges' "$(@arr "$@")"
}

: <<'DOC'
A beta tag points at staging on the internal forges and main on the staging
ones.
DOC
__shellops_promotion__beta() {
  @obj \
    '.internal' "$(__shellops_promotion__branches staging)" \
    '.staging' "$(__shellops_promotion__branches main)"
}

: <<'DOC'
An rc tag points at staging and preview on the internal forges, main on the
staging ones and preview on the public ones.
DOC
__shellops_promotion__rc() {
  @obj \
    '.internal' "$(__shellops_promotion__branches staging preview)" \
    '.staging' "$(__shellops_promotion__branches main)" \
    '.public'  "$(__shellops_promotion__branches preview)"
}

: <<'DOC'
A stable tag points at every branch: staging, preview and released on the
internal forges, main on the staging ones, preview and main on the public
ones.
DOC
__shellops_promotion__stable() {
  @obj \
    '.internal' "$(__shellops_promotion__branches staging preview released)" \
    '.staging' "$(__shellops_promotion__branches main)" \
    '.public'  "$(__shellops_promotion__branches preview main)"
}

: <<'DOC'
Prints the forge-branch targets for the branches named, in that order.

  __shellops_promotion__branches staging preview  ->  [{"kind": "forge-branch", "branch": "staging"}, {"kind": "forge-branch", "branch": "preview"}]
DOC
__shellops_promotion__branches() {
  @map __shellops_promotion__branch "$(@arr "$@")"
}

: <<'DOC'
@map callback: the forge-branch target for the wrapped branch <name>.
DOC
__shellops_promotion__branch() {
  @obj '.kind' forge-branch '.branch' "$(@unwrap "$1")"
}
