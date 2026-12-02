#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/git/forge.sh" \
  "$SHELLOPS_DIR/lib/releases/mirror.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
What the release site does (release.site.op.sh beside this file): the site
is the releases of a repository on a forge, and a version is a tag that gets
a release there. The forge's own kind publishes it, so a ladder names no
forge to put a release on one.

The site is {"kind": "release", "repository": {...}}:
  repository  The repository the release is on, as lib/git/forge.sh reads
              it. It names its forge, and the variable its token is in.

The version is {"tag": ..., "commit": ...}:
  tag  The tag the release is for. The repository has it already: a ladder
       puts the release site after the branch site that pushes the tag.

The body of the release is the release notes of the tag, read off the forge
of the run with FORGE_ADMIN_TOKEN and written for a reader on another forge.
FRAGMENT

: <<'FUN'
Puts the version <version> at the site <site>, named <name>: publishes the
release of the version's tag on the site's repository. Non-zero when the
repository names no forge or no token, the version names no tag, the notes
cannot be read, or the forge refuses the release.

Usage: __releases__release_site__put <name> <site> <version>
FUN
__releases__release_site__put() {
  @obj __releases__release_site__put__no_repository
  @get __releases__release_site__put__repository "$2" '.repository' "$__releases__release_site__put__no_repository"
  @get __releases__release_site__put__tag "$3" '.tag' ''

  if @is_false "$(git__forge__named "$__releases__release_site__put__repository")"; then
    error "site: a release site names a repository on a forge, and ${1} does not: $2"
    return 1
  fi
  if ! @defined "$__releases__release_site__put__tag"; then
    error "site: a release is for a tag, and this version names none: $3"
    return 1
  fi

  git__forge__token __releases__release_site__put__token "$__releases__release_site__put__repository" || return 1
  releases__mirror__notes __releases__release_site__put__notes "$__releases__release_site__put__tag" "${FORGE_ADMIN_TOKEN:-}" || return 1

  @arr __releases__release_site__put__no_artifacts
  @set __releases__release_site__put__options "$__releases__release_site__put__repository" \
    '.tag'       "$__releases__release_site__put__tag" \
    '.body'      "$__releases__release_site__put__notes" \
    '.token'     "$__releases__release_site__put__token" \
    '.artifacts' "$__releases__release_site__put__no_artifacts"

  info "${1}: publishing the release of ${__releases__release_site__put__tag} on $(git__forge__name "$__releases__release_site__put__repository")."
  forge__publish_release "$__releases__release_site__put__options"
}
