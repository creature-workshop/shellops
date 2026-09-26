#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/bump/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/git/remotes.sh" \
  "$SHELLOPS_DIR/lib/git/tags.sh" \
  "$SHELLOPS_DIR/lib/releases/record.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
The trunk's job after a landing: the merge commit at the tip is tagged dev
directly, and nothing is committed (ADR.3@global, ADR.44@shellops). The
version is the one the trunk's lock names or the one the reviews merged
since the last stable earn, whichever is higher, and the counter is that
version's next, read off the tags; the tag is pushed on its own, and a
counter another run took first is retried past, since a tag that exists
cannot be pushed again (ADR.17@global). On the trunk the lock holds the
version and dev alone, a name no tag ever carries, so the tags alone carry
the count.
MODULE

# CONST: The tier a landing earns, the one the trunk's lock names.
__releases__land__TIER="dev"

: <<'PUB_FUN'
Tags HEAD, the landing at the trunk's tip, as the next dev prerelease of the
version the trunk is on, pushes the tag to origin, and prints it. Fails when
the lock holds anything but a version and dev, when the version cannot
be planned, or when the push is refused RELEASE_PUSH_ATTEMPTS times over.

  releases__release_land  ->  0.67.0-4.dev

Usage: releases__release_land
PUB_FUN
releases__release_land() {
  __releases__release_land__version="$(releases__land__version)" || return 1
  log "Landing: the trunk is on ${__releases__release_land__version}."

  releases__land__tag "$__releases__release_land__version"
}

: <<'PUB_FUN'
Prints true when the lock at HEAD holds a version and a tier alone, the
name the trunk holds under ADR.44@shellops, and false when it holds a tag's
name or a version alone. Fails when the lock cannot be read.

  releases__land__trunk_holds_tier  ->  true    (latest 0.67.0-dev)
  releases__land__trunk_holds_tier  ->  false   (latest 0.66.0-dev.102)

Usage: releases__land__trunk_holds_tier
PUB_FUN
releases__land__trunk_holds_tier() {
  __releases__land__trunk_holds_tier__parsed="$(versions__parse_version "$(releases__record__field latest)")" || return 1

  @succeeds [ "$(@get "$__releases__land__trunk_holds_tier__parsed" '.form' '')" = "$versions__FORM_TIER" ]
}

: <<'PUB_FUN'
Prints the version a landing on the trunk is on: the one the lock names,
or the last stable moved by the level the reviews merged since it declare,
whichever is higher (ADR.17@global). The lock is the floor a person
set; the labels raise it when the work since the stable earns more, and the
lock catches up through a version bump of its own. Fails when the
lock holds anything but a version and dev alone, or the forge cannot be
asked.

  releases__land__version  ->  0.67.0   (lock 0.67.0-dev, last stable 0.65.0, a feature since)
  releases__land__version  ->  0.66.0   (lock 0.65.1-dev, last stable 0.65.0, a feature since)

Usage: releases__land__version
PUB_FUN
releases__land__version() {
  __releases__land__version__named="$(releases__land__manifest_version)" || return 1
  __releases__land__version__earned="$(releases__land__earned_version)" || return 1

  if @is_true "$(versions__version_is_newer "$__releases__land__version__earned" "$__releases__land__version__named")"; then
    log "The reviews merged since the last stable earn ${__releases__land__version__earned}, past the ${__releases__land__version__named} the lock names."
    println "$__releases__land__version__earned"
    return 0
  fi

  println "$__releases__land__version__named"
}

: <<'PUB_FUN'
Prints the version the trunk's lock names, and fails naming what it
holds when that is not a version and dev alone: on the trunk the lock
carries no counter and no other tier (ADR.44@shellops).

  releases__land__manifest_version  ->  0.67.0   (latest 0.67.0-dev)

Usage: releases__land__manifest_version
PUB_FUN
releases__land__manifest_version() {
  __releases__land__manifest_version__latest="$(releases__record__field latest)" || return 1
  __releases__land__manifest_version__parsed="$(versions__parse_version "$__releases__land__manifest_version__latest")" || return 1

  if [ "$(@get "$__releases__land__manifest_version__parsed" '.form' '')" != "$versions__FORM_TIER" ] \
    || [ "$(@get "$__releases__land__manifest_version__parsed" '.pre_type' '')" != "$__releases__land__TIER" ]; then
    error "release land: the trunk's lock holds ${__releases__land__manifest_version__latest}; on the trunk it holds the version and dev alone, 0.67.0-dev, and a tag's name only on a record off it (ADR.44@shellops)."
    return 1
  fi

  versions__version_of "$__releases__land__manifest_version__latest"
}

: <<'PUB_FUN'
Prints the version the reviews merged since the last stable earn: the
stable's numbers moved at the level their labels declare, and 0.0.0 moved
when no stable was ever cut, so the window then is the whole history. Fails
when the forge cannot be asked.

  releases__land__earned_version  ->  0.66.0   (last stable 0.65.0, a type/feature review since)

Usage: releases__land__earned_version
PUB_FUN
releases__land__earned_version() {
  __releases__land__earned_version__stable="$(versions__latest_release_version)"
  __releases__land__earned_version__since="$(__releases__land__stable_date "$__releases__land__earned_version__stable")"
  __releases__land__earned_version__reviews="$(forge__merged_reviews_since "$__releases__land__earned_version__since" "$(forge__default_branch)")" || return 1
  __releases__land__earned_version__labels="$(bump__aggregate_code_review_labels "$__releases__land__earned_version__reviews")" || return 1

  bump__version_at_level "${__releases__land__earned_version__stable:-0.0.0}" "$__releases__land__earned_version__labels"
}

: <<'FUN'
Prints when the stable <version> was tagged, in whichever form the tag was
written, and nothing for no stable at all, which leaves the window open.
FUN
__releases__land__stable_date() {
  if ! @defined "$1"; then
    printf '\n'
    return 0
  fi

  git__tag_date "$(versions__tag_for_version "$1")"
}

: <<'PUB_FUN'
Tags HEAD as the next dev prerelease of <version> and pushes the tag on its
own, printing it. The counter is read off origin's tags fresh before each
attempt, so a run racing this one for the same counter loses the push and
not the landing: the tag it took is dropped here and the next counter
tried, up to RELEASE_PUSH_ATTEMPTS times. Fails when every attempt is
refused.

  releases__land__tag 0.67.0  ->  0.67.0-4.dev

Usage: releases__land__tag <version>
PUB_FUN
releases__land__tag() {
  __releases__land__tag__attempt=1

  while : ; do
    git__remotes__fetch_tags origin || return 1
    __releases__land__tag__name="$(releases__land__next_name "$1")" || return 1
    git__tag_annotate "$__releases__land__tag__name" || return 1

    if git__push_tag origin "$__releases__land__tag__name"; then
      log "Tagged the landing ${__releases__land__tag__name}; its tag's pipeline publishes it."
      println "$__releases__land__tag__name"
      return 0
    fi

    git__tag_delete "$__releases__land__tag__name"
    if [ "$__releases__land__tag__attempt" -ge "$RELEASE_PUSH_ATTEMPTS" ]; then
      fatal "release land: the tag was refused ${RELEASE_PUSH_ATTEMPTS} times over; the counter of ${1} kept being taken."
      return 1
    fi

    __releases__land__tag__attempt=$((__releases__land__tag__attempt + 1))
    log "The push of ${__releases__land__tag__name} was refused: another run took the counter. Trying the next (attempt ${__releases__land__tag__attempt}/${RELEASE_PUSH_ATTEMPTS})."
  done
}

: <<'PUB_FUN'
Prints the name the next dev tag of <version> takes: the version, its next
counter as the tags the clone holds leave it, and dev.

  releases__land__next_name 0.67.0  ->  0.67.0-4.dev

Usage: releases__land__next_name <version>
PUB_FUN
releases__land__next_name() {
  __releases__land__next_name__counter="$(versions__next_counter "$1")" || return 1

  versions__prerelease_name "$1" "$__releases__land__next_name__counter" "$__releases__land__TIER"
}
