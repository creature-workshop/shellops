# lib/releases/hop.sh (module)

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

## Public functions

### `releases__release_hop`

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

## Private functions

- `__releases__hop__climb`
- `__releases__hop__tag_commit`
- `__releases__hop__next_version`
- `__releases__hop__is_ours`
- `__releases__hop__hand_mode`
- `__releases__hop__already_minted`
- `__releases__hop__line_stands_at`
- `__releases__hop__mint`

## Constants and variables

### `__releases__hop__STABLE` (private constant)

The rung a clean version sits on, the versions library's word for it.

### `__releases__hop__FLOOR` (private constant)

The rung a climb starts from: the one a merge's own release mints.

### `__releases__hop__PROMOTE_LABELS` (private constant)

The labels the next version is planned from: a promotion's own, which moves
a version one rung up the ladder (ADR 000019).

