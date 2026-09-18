#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/bump/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/promotion/api.sh" \
  "$SHELLOPS_DIR/lib/releases/candidate.sh" \
  "$SHELLOPS_DIR/lib/releases/prepare.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
The hop a tag's own pipeline makes (ADR 000033). A tag has reached every
deployment site its rung points at, and manifest.json's auto-promote-until
hands the rung above it to the pipeline rather than to a person; so the tag's
own commit is proven as that rung's candidate, the same proof a merge is put
through (ADR 000025), and on green the next version is recorded and tagged on
the release line. That tag's pipeline hops again, so a dev tag climbs to the
rung the key names with no hand on it.

Nothing is merged and no merge request is opened: the hop adds one version
record to the line the tag already stands on. Where the ladder stops -- at the
key, on a line that has moved, on a hop another run already minted -- the job
log says which and the hop ends clean, so the ladder climbs from wherever the
line now stands.
DOC

# The rung a clean version sits on, the versions library's word for it.
__releases_hop__STABLE="stable"

# The labels the next version is planned from: a promotion's own, which moves
# a version one rung up the ladder (ADR 000019).
__releases_hop__PROMOTE_LABELS="$(@arr meta/promote)"

: <<'DOC'
Climbs one rung from the tag recording <version>: the rung above it worked
out, the hop left alone when it is a person's, the tag's own commit proven as
that rung's candidate, and on green the next version recorded and tagged on
the release line.

Returns 0 on the hop, and on every stop that is not a failure: the top of the
ladder, a rung above the key, a hop already minted, a release line that has
moved off the tag, and a record push a merge landed before. Non-zero when no
tag records <version>, the candidate is not proven, or the tag push fails.

  release_hop 1.2.0-beta.1  ->  mints and tags 1.2.0-rc.1 on the release line

Usage: release_hop <version>
DOC
release_hop() {
  __release_hop__commit="$(__releases_hop__tag_commit "$1")" || return 1
  __release_hop__next="$(__releases_hop__next_version "$1")" || return 1

  __release_hop__ours="$(__releases_hop__is_ours "$__release_hop__next" "$__release_hop__commit")" || return 1
  if @is_false "$__release_hop__ours"; then
    return 0
  fi

  __release_hop__minted="$(__releases_hop__already_minted "$__release_hop__next")"
  if @is_true "$__release_hop__minted"; then
    return 0
  fi

  __release_hop__stands="$(__releases_hop__line_stands_at "$__release_hop__commit")" || return 1
  if @is_false "$__release_hop__stands"; then
    return 0
  fi

  release_candidate "$__release_hop__commit" "$__release_hop__next" || return 1

  __releases_hop__mint "$__release_hop__next"
}

: <<'DOC'
Prints the commit the tag recording <version> stands on. Fails naming the
version when no tag records it: a hop is cut from the tag's own commit, so
there is nothing to hop from without one.

  __releases_hop__tag_commit 1.2.0-beta.1  ->  9bd382fa2c0e...

Usage: __releases_hop__tag_commit <version>
DOC
__releases_hop__tag_commit() {
  __releases_hop__tag_commit__tag="$(tag_for_version "$1")"
  if ! @defined "$__releases_hop__tag_commit__tag"; then
    error "release hop: no tag records ${1}, so there is no commit to hop from."
    return 1
  fi

  git_commit_of "$__releases_hop__tag_commit__tag"
}

: <<'DOC'
Prints the version one rung above <version>: the next channel up the ladder,
and past rc the clean version, which is the stable hop. Prints nothing for a
clean version, saying in the log that it stands on the ladder's top rung.

  __releases_hop__next_version 1.2.0-beta.1  ->  1.2.0-rc.1
  __releases_hop__next_version 1.2.0-rc.1    ->  1.2.0
  __releases_hop__next_version 1.2.0         ->  (nothing)

Usage: __releases_hop__next_version <version>
DOC
__releases_hop__next_version() {
  __releases_hop__next_version__rung="$(promotion_rung_of_version "$1")" || return 1
  if [ "$__releases_hop__next_version__rung" = "$__releases_hop__STABLE" ]; then
    log "${1} stands on the ladder's top rung; there is nothing above it to hop to."
    return 0
  fi

  __releases_hop__next_version__channel="$(default_channel)" || return 1

  compute_next_version "$1" "$__releases_hop__PROMOTE_LABELS" "$__releases_hop__next_version__channel"
}

: <<'DOC'
Prints true when the hop to <next> is this pipeline's to mint, false when it
is a person's. A hop above the rung auto-promote-until names is opened as a
merge request instead (ADR 000033), and the log says so, naming that rung, the
commit <commit> the reviewed hop would carry, and the command that opens it.
An empty <next> is the top of the ladder, which __releases_hop__next_version
has already reported.

  <auto-promote-until: rc>  __releases_hop__is_ours 1.2.0-rc.1 9bd382fa  ->  true
  <auto-promote-until: rc>  __releases_hop__is_ours 1.2.0 9bd382fa       ->  false

Usage: __releases_hop__is_ours <next> <commit>
DOC
__releases_hop__is_ours() {
  if ! @defined "$1"; then
    @false
    return 0
  fi

  __releases_hop__is_ours__automatic="$(promotion_hop_is_automatic "$1")" || return 1
  if @is_true "$__releases_hop__is_ours__automatic"; then
    @true
    return 0
  fi

  __releases_hop__is_ours__rung="$(promotion_rung_of_version "$1")" || return 1
  __releases_hop__is_ours__key="$(auto_promote_until)" || return 1
  log "The ${__releases_hop__is_ours__rung} rung is a person's: auto-promote-until names ${__releases_hop__is_ours__key} as the last rung this pipeline mints on its own. ${2} is the commit it would carry; run ops promote $(__releases_hop__hand_mode "$1") to open the merge request for ${1}."
  @false
}

: <<'DOC'
Prints the ops promote mode that opens the hop to <version> by hand: --release
for the clean version an rc earns, --up for every rung below it.

  __releases_hop__hand_mode 1.2.0       ->  --release
  __releases_hop__hand_mode 1.2.0-rc.1  ->  --up

Usage: __releases_hop__hand_mode <version>
DOC
__releases_hop__hand_mode() {
  if [ "$(promotion_rung_of_version "$1")" = "$__releases_hop__STABLE" ]; then
    printf -- '--release\n'
    return 0
  fi

  printf -- '--up\n'
}

: <<'DOC'
Prints true when a tag already records <version>, in either form, so the hop
to it has been minted and this run has nothing to add; false when none does.
A hop mints its version once, and the run that finds it minted is a re-run of
the tag pipeline or a second run racing it.

  __releases_hop__already_minted 1.2.0-rc.1  ->  false

Usage: __releases_hop__already_minted <version>
DOC
__releases_hop__already_minted() {
  __releases_hop__already_minted__tag="$(tag_for_version "$1")"
  if ! @defined "$__releases_hop__already_minted__tag"; then
    @false
    return 0
  fi

  log "${1} is already tagged; the hop to it is minted and this run adds nothing."
  @true
}

: <<'DOC'
Prints true when the release line on origin still stands at <commit>, read
fresh from the remote, and false when it has moved, saying where it stands
now. A merge that landed since mints a dev tag of its own, and that tag
carries the ladder up from the new tip, so a hop onto a moved line is refused
rather than replanned onto it.

Usage: __releases_hop__line_stands_at <commit>
DOC
__releases_hop__line_stands_at() {
  __releases_hop__line_stands_at__line="$(release_line)"
  git fetch --quiet origin "$__releases_hop__line_stands_at__line" || return 1
  __releases_hop__line_stands_at__tip="$(git_commit_of FETCH_HEAD)" || return 1

  if [ "$__releases_hop__line_stands_at__tip" = "$1" ]; then
    @true
    return 0
  fi

  log "${__releases_hop__line_stands_at__line} stands at ${__releases_hop__line_stands_at__tip}, no longer at the ${1} this tag was cut from. The merge that moved it mints a tag of its own, and the ladder climbs from there."
  @false
}

: <<'DOC'
Records and tags <version> on the commit this checkout stands at and pushes
both: the version record to the release line, then the tag, whose own pipeline
hops again.

A rejected record push means a merge landed on the line between the guard and
the push. That merge mints a tag of its own and the ladder climbs from there,
so the hop says so and ends clean, with no tag reaching the forge; nothing is
replanned onto the moved tip.

Usage: __releases_hop__mint <version>
DOC
__releases_hop__mint() {
  cut_fresh_release "$1"

  if ! push_release_commit; then
    log "The record push was rejected: a merge landed on $(release_line) while the hop ran. ${1} is not minted here, and that merge's own tag climbs instead."
    return 0
  fi

  push_release_tag "$1" || return 1

  log "Minted ${1}; its tag's pipeline takes the ladder from here."
}
