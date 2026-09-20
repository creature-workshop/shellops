#!/usr/bin/env bash

:<<'DOC'
shellops's own ladder: dev, alpha, beta, rc and stable, and what a tag at
each points to at its three sites, internal, staging and public, the forge
sets shellops promotes across. A target is a forge-branch, a branch there
that moves to the tag, in the order they move: ADR 000020's table. A site is
a forges site, made of the forges that show it, each as lib/sites/forges.sh
reads it:
the box's GitLab is origin and Forgejo follows it by mirror; a copy on
gitlab.com or github.com names its host, its namespace there, and the user
and token variable the bot pushes with.
See lib/promotion/api.sh for what the roles mean.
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
      dev)       @obj ;;
      alpha)     __shellops_promotion__alpha ;;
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

__shellops_promotion__GITLAB_COM="https://gitlab.com"
__shellops_promotion__GITHUB_COM="https://github.com"

: <<'FUN'
The three sites by the forges at each: the internal duo is the box's GitLab,
origin, and the Forgejo it mirrors to; the staging duo is the private copy
on each public host, and the public duo the public one.
FUN
__shellops_promotion__sites() {
  __shellops_promotion__sites__internal="$(__shellops_promotion__forges \
    "$(@obj '.forge' gitlab '.remote' origin)" \
    "$(@obj '.forge' forgejo '.mirrored' "$(@true)")"
  )"
  __shellops_promotion__sites__staging="$(__shellops_promotion__forges \
    "$(__shellops_promotion__gitlab_com staging-gitlab creature-workshop/staging shellops)" \
    "$(__shellops_promotion__github staging-github creature-workshop shellops-staging)"
  )"
  __shellops_promotion__sites__public="$(__shellops_promotion__forges \
    "$(__shellops_promotion__gitlab_com public-gitlab creature-workshop shellops)" \
    "$(__shellops_promotion__github public-github creature-workshop shellops)"
  )"

  @obj \
    '.internal' "$__shellops_promotion__sites__internal" \
    '.staging'  "$__shellops_promotion__sites__staging" \
    '.public'   "$__shellops_promotion__sites__public"
}

: <<'FUN'
Prints a site made of the forges given, as a struct.

  __shellops_promotion__forges '{"remote": "origin"}'  ->  {"kind": "forges", "forges": [{"remote": "origin"}]}
FUN
__shellops_promotion__forges() {
  @obj '.kind' forges '.forges' "$(@arr "$@")"
}

: <<'FUN'
Prints the forge for a copy of shellops on gitlab.com, reached as <remote>,
at the project <owner>/<repo> there, pushed to and asked with the gitlab.com
promotion token.

  __shellops_promotion__gitlab_com public-gitlab creature-workshop shellops
    ->  {"forge": "gitlab", "remote": "public-gitlab", "host": "https://gitlab.com", "owner": "creature-workshop", "repo": "shellops", ...}
FUN
__shellops_promotion__gitlab_com() {
  @obj \
    '.forge'     gitlab \
    '.remote'    "$1" \
    '.host'      "$__shellops_promotion__GITLAB_COM" \
    '.owner'     "$2" \
    '.repo'      "$3" \
    '.user'      oauth2 \
    '.token_env' GITLAB_PROMOTION_TOKEN
}

: <<'FUN'
Prints the forge for a copy of shellops on github.com, reached as <remote>,
at the repository <owner>/<repo> there, pushed to and asked with the
github.com promotion token.

  __shellops_promotion__github staging-github creature-workshop shellops-staging
    ->  {"forge": "github", "remote": "staging-github", "host": "https://github.com", "owner": "creature-workshop", "repo": "shellops-staging", ...}
FUN
__shellops_promotion__github() {
  @obj \
    '.forge'     github \
    '.remote'    "$1" \
    '.host'      "$__shellops_promotion__GITHUB_COM" \
    '.owner'     "$2" \
    '.repo'      "$3" \
    '.user'      x-access-token \
    '.token_env' GITHUB_PROMOTION_TOKEN
}

: <<'FUN'
An alpha tag points at no branch, and reaches the internal site so that the
forge mirrored there proves the candidate by its own run (ADR 000025).
FUN
__shellops_promotion__alpha() {
  @obj '.internal' "$(@arr)"
}

: <<'FUN'
A beta tag points at staging on the internal forges and main on the staging
ones.
FUN
__shellops_promotion__beta() {
  @obj \
    '.internal' "$(__shellops_promotion__branches staging)" \
    '.staging' "$(__shellops_promotion__branches main)"
}

: <<'FUN'
An rc tag points at staging and preview on the internal forges, main on the
staging ones and preview on the public ones.
FUN
__shellops_promotion__rc() {
  @obj \
    '.internal' "$(__shellops_promotion__branches staging preview)" \
    '.staging' "$(__shellops_promotion__branches main)" \
    '.public'  "$(__shellops_promotion__branches preview)"
}

: <<'FUN'
A stable tag points at every branch: staging, preview and released on the
internal forges, main on the staging ones, preview and main on the public
ones.
FUN
__shellops_promotion__stable() {
  @obj \
    '.internal' "$(__shellops_promotion__branches staging preview released)" \
    '.staging' "$(__shellops_promotion__branches main)" \
    '.public'  "$(__shellops_promotion__branches preview main)"
}

: <<'FUN'
Prints the forge-branch targets for the branches named, in that order.

  __shellops_promotion__branches staging preview  ->  [{"kind": "forge-branch", "branch": "staging"}, {"kind": "forge-branch", "branch": "preview"}]
FUN
__shellops_promotion__branches() {
  @map __shellops_promotion__branch "$(@arr "$@")"
}

: <<'FUN'
@map callback: the forge-branch target for the wrapped branch <name>.
FUN
__shellops_promotion__branch() {
  @obj '.kind' forge-branch '.branch' "$(@unwrap "$1")"
}
