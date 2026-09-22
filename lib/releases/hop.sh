#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/bump/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/promotion/api.sh" \
  "$SHELLOPS_DIR/lib/releases/candidate.sh" \
  "$SHELLOPS_DIR/lib/releases/prepare.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
The climb a dev tag's own pipeline makes (ADRs 000033 and 000034). A merge's
release cut the tag and its record, and manifest.json's auto-promote-until
hands the rungs above dev to the pipeline rather than to a person; so the
record is proven as the next rung's candidate, the same proof a merge is put
through (ADR 000025), and on green the record at the line's tip is rewritten
in place to the next version and tagged, under a lease on the commit the
line stood at. The rewritten record is then proven as the rung above, and so
on up to the rung the key names, in this one run.

Nothing is merged, no merge request is opened, and the line gains no commit:
each rung rewrites the one record the merge's release cut, and the tag below
stays on the commit that was proven, off the line. Where the climb stops --
at the key, on a line that has moved, on a rung another run already minted,
on a lease a merge broke -- the job log says which and the climb ends clean
at the rung it had, so the ladder climbs from wherever the line now stands.
A tag above dev climbs nothing: its pipeline promotes it, and the climb it
belongs to is the dev tag's.
MODULE

# CONST: The rung a clean version sits on, the versions library's word for it.
__releases__hop__STABLE="stable"

# CONST: The rung a climb starts from: the one a merge's own release mints.
__releases__hop__FLOOR="dev"

: <<'CONST'
The labels the next version is planned from: a promotion's own, which moves
a version one rung up the ladder (ADR 000019).
CONST
__releases__hop__PROMOTE_LABELS="$(@arr meta/promote)"

: <<'PUB_FUN'
Climbs from the tag recording <version> to the rung auto-promote-until names:
each rung above worked out in turn, the record proven as that rung's
candidate, and on green the record rewritten to it and tagged. Climbs nothing
from a tag above dev, saying so.

Returns 0 on every rung climbed and on every stop that is not a failure: a
tag above dev, the top of the ladder, a rung above the key, a rung already
minted, a release line that has moved off the record, and a lease a merge
broke. Non-zero when no tag records <version>, a candidate is not proven, or
a tag push fails.

  releases__release_hop 1.2.0-dev.7  ->  mints and tags 1.2.0-alpha.1, 1.2.0-beta.1 and 1.2.0-rc.1 on the one record

Usage: releases__release_hop <version>
PUB_FUN
releases__release_hop() {
  __releases__release_hop__rung="$(promotion__rung_of_version "$1")" || return 1
  if [ "$__releases__release_hop__rung" != "$__releases__hop__FLOOR" ]; then
    log "${1} stands on the ${__releases__release_hop__rung} rung; a climb is the ${__releases__hop__FLOOR} tag's own, and this run climbs nothing."
    return 0
  fi

  __releases__release_hop__commit="$(__releases__hop__tag_commit "$1")" || return 1

  __releases__hop__climb "$1" "$__releases__release_hop__commit"
}

: <<'FUN'
Climbs one rung from <version>, whose record stands at <commit> on the
release line, then the rung above from the rewritten record, until a stop:
the rung above worked out; the hop left alone when it is a person's or
already minted; the line checked to stand at the record; the record proven
as the candidate; then the rewrite, whose commit the next rung climbs from.
Returns as releases__release_hop does.

Usage: __releases__hop__climb <version> <commit>
FUN
__releases__hop__climb() {
  __releases__hop__climb__next="$(__releases__hop__next_version "$1")" || return 1

  __releases__hop__climb__ours="$(__releases__hop__is_ours "$__releases__hop__climb__next" "$2")" || return 1
  if @is_false "$__releases__hop__climb__ours"; then
    return 0
  fi

  __releases__hop__climb__minted="$(__releases__hop__already_minted "$__releases__hop__climb__next")"
  if @is_true "$__releases__hop__climb__minted"; then
    return 0
  fi

  __releases__hop__climb__stands="$(__releases__hop__line_stands_at "$2")" || return 1
  if @is_false "$__releases__hop__climb__stands"; then
    return 0
  fi

  releases__release_candidate "$2" "$__releases__hop__climb__next" || return 1

  __releases__hop__climb__rewritten="$(__releases__hop__mint "$__releases__hop__climb__next" "$2")" || return 1
  if ! @defined "$__releases__hop__climb__rewritten"; then
    return 0
  fi

  __releases__hop__climb "$__releases__hop__climb__next" "$__releases__hop__climb__rewritten"
}

: <<'FUN'
Prints the commit the tag recording <version> stands on. Fails naming the
version when no tag records it: a climb starts from the tag's own commit, so
there is nothing to climb from without one.

  __releases__hop__tag_commit 1.2.0-dev.7  ->  9bd382fa2c0e...

Usage: __releases__hop__tag_commit <version>
FUN
__releases__hop__tag_commit() {
  __releases__hop__tag_commit__tag="$(versions__tag_for_version "$1")"
  if ! @defined "$__releases__hop__tag_commit__tag"; then
    error "release hop: no tag records ${1}, so there is no commit to climb from."
    return 1
  fi

  git__commit_of "$__releases__hop__tag_commit__tag"
}

: <<'FUN'
Prints the version one rung above <version>: the next channel up the ladder,
and past rc the clean version, which is the stable hop. Prints nothing for a
clean version, saying in the log that it stands on the ladder's top rung.

  __releases__hop__next_version 1.2.0-beta.1  ->  1.2.0-rc.1
  __releases__hop__next_version 1.2.0-rc.1    ->  1.2.0
  __releases__hop__next_version 1.2.0         ->  (nothing)

Usage: __releases__hop__next_version <version>
FUN
__releases__hop__next_version() {
  __releases__hop__next_version__rung="$(promotion__rung_of_version "$1")" || return 1
  if [ "$__releases__hop__next_version__rung" = "$__releases__hop__STABLE" ]; then
    log "${1} stands on the ladder's top rung; there is nothing above it to hop to."
    return 0
  fi

  __releases__hop__next_version__channel="$(bump__default_channel)" || return 1

  bump__compute_next_version "$1" "$__releases__hop__PROMOTE_LABELS" "$__releases__hop__next_version__channel"
}

: <<'FUN'
Prints true when the hop to <next> is this pipeline's to mint, false when it
is a person's. A hop above the rung auto-promote-until names is opened as a
merge request instead (ADR 000033), and the log says so, naming that rung, the
commit <commit> the reviewed hop would carry, and the command that opens it.
An empty <next> is the top of the ladder, which __releases__hop__next_version
has already reported.

  <auto-promote-until: rc>  __releases__hop__is_ours 1.2.0-rc.1 9bd382fa  ->  true
  <auto-promote-until: rc>  __releases__hop__is_ours 1.2.0 9bd382fa       ->  false

Usage: __releases__hop__is_ours <next> <commit>
FUN
__releases__hop__is_ours() {
  if ! @defined "$1"; then
    @false
    return 0
  fi

  __releases__hop__is_ours__automatic="$(promotion__hop_is_automatic "$1")" || return 1
  if @is_true "$__releases__hop__is_ours__automatic"; then
    @true
    return 0
  fi

  __releases__hop__is_ours__rung="$(promotion__rung_of_version "$1")" || return 1
  __releases__hop__is_ours__key="$(bump__auto_promote_until)" || return 1
  log "The ${__releases__hop__is_ours__rung} rung is a person's: auto-promote-until names ${__releases__hop__is_ours__key} as the last rung this pipeline mints on its own. ${2} is the commit it would carry; run ops promote $(__releases__hop__hand_mode "$1") to open the merge request for ${1}."
  @false
}

: <<'FUN'
Prints the ops promote mode that opens the hop to <version> by hand: --release
for the clean version an rc earns, --up for every rung below it.

  __releases__hop__hand_mode 1.2.0       ->  --release
  __releases__hop__hand_mode 1.2.0-rc.1  ->  --up

Usage: __releases__hop__hand_mode <version>
FUN
__releases__hop__hand_mode() {
  if [ "$(promotion__rung_of_version "$1")" = "$__releases__hop__STABLE" ]; then
    printf -- '--release\n'
    return 0
  fi

  printf -- '--up\n'
}

: <<'FUN'
Prints true when a tag already records <version>, in either form, so the hop
to it has been minted and this run has nothing to add; false when none does.
A hop mints its version once, and the run that finds it minted is a re-run of
the tag pipeline or a second run racing it.

  __releases__hop__already_minted 1.2.0-rc.1  ->  false

Usage: __releases__hop__already_minted <version>
FUN
__releases__hop__already_minted() {
  __releases__hop__already_minted__tag="$(versions__tag_for_version "$1")"
  if ! @defined "$__releases__hop__already_minted__tag"; then
    @false
    return 0
  fi

  log "${1} is already tagged; the hop to it is minted and this run adds nothing."
  @true
}

: <<'FUN'
Prints true when the release line on origin still stands at <commit>, read
fresh from the remote, and false when it has moved, saying where it stands
now. A merge that landed since mints a dev tag of its own, and that tag
carries the ladder up from the new tip, so a hop onto a moved line is refused
rather than replanned onto it.

Usage: __releases__hop__line_stands_at <commit>
FUN
__releases__hop__line_stands_at() {
  __releases__hop__line_stands_at__line="$(releases__release_line)"
  git fetch --quiet origin "$__releases__hop__line_stands_at__line" || return 1
  __releases__hop__line_stands_at__tip="$(git__commit_of FETCH_HEAD)" || return 1

  if [ "$__releases__hop__line_stands_at__tip" = "$1" ]; then
    @true
    return 0
  fi

  log "${__releases__hop__line_stands_at__line} stands at ${__releases__hop__line_stands_at__tip}, no longer at the ${1} this climb was on. The merge that moved it mints a tag of its own, and the ladder climbs from there."
  @false
}

: <<'FUN'
Rewrites the record at the tip to <version> and tags it, pushes the rewrite
over the release line under a lease on <previous>, then pushes the tag,
whose own pipeline promotes it; prints the rewritten commit.

A lease a merge broke means the line moved between the guard and the push.
That merge mints a tag of its own and the ladder climbs from there, so the
climb says so, prints nothing and ends clean, with no tag reaching the forge;
nothing is replanned onto the moved tip.

Usage: __releases__hop__mint <version> <previous>
FUN
__releases__hop__mint() {
  releases__prepare__rewrite "$1"

  if ! releases__prepare__push_rewrite "$2"; then
    log "The record push was refused: a merge landed on $(releases__release_line) while the climb ran. ${1} is not minted here, and that merge's own tag climbs instead."
    return 0
  fi

  releases__push_release_tag "$1" || return 1

  log "Minted ${1} on the rewritten record; its tag's pipeline promotes it."
  git__commit_of HEAD
}
