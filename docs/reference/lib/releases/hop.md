# lib/releases/hop.sh (module)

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

## Public functions

### `release_hop`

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

## Private functions

`__releases_hop__tag_commit`, `__releases_hop__next_version`, `__releases_hop__is_ours`, `__releases_hop__hand_mode`, `__releases_hop__already_minted`, `__releases_hop__line_stands_at`, `__releases_hop__mint`

## Constants and variables

### `__releases_hop__STABLE` (private constant)

The rung a clean version sits on, the versions library's word for it.

### `__releases_hop__PROMOTE_LABELS` (private constant)

The labels the next version is planned from: a promotion's own, which moves
a version one rung up the ladder (ADR 000019).

