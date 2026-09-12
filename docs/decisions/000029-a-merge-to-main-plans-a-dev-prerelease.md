# 000029 — A merge to main plans a dev prerelease; a clean version comes from a promotion

2026-09-12

## Context

ADR 000019 puts every rung on a tag minted by a merge into main and says an
unlabelled merge falls back to the next dev. The planner did not: on a clean
version it inferred a level from the labels and planned the clean version at
that level, so 0.63.3 plus any merge minted 0.63.4, and every merge to main
was a release. The ladder makes a merge a dev build and earns each rung by
promotion (ADR 000025), and the planner has to say the same.

Not every consumer of the planner climbs the ladder. A site or a Rust CLI
whose deliverable is the same on every forge may want the release per merge
it has today, and the choice belongs to the repository, not to the planner.

## Decision

The labels pick the level, as they do: `crit/*` moves major, `type/feature`
or `area/new` moves minor, anything else moves patch. On a clean version the
repository's `manifest.json` picks the track through one key,
`default-channel`, named for a rung so it can widen without a redesign:

- `dev`, and the default when the key is absent: a merge carrying no
  channel label plans the next dev prerelease at the level, 0.63.3 plus a
  fix planning 0.63.4-dev.1 and plus a feature 0.64.0-dev.1. Further
  merges increment dev. A clean version is planned only by a merge carrying
  `meta/release`, which is what `ops promote` opens for stable.
- `stable`: a merge plans the clean version at the level, a release per
  merge. `meta/experimental` still opens a dev series.

A prerelease plans the same on either channel: the next dev, one rung up
under `meta/promote`, or the clean version under `meta/release`.

The channel decides only the track of an unlabelled merge. Which rungs a
consumer climbs stays the whole ladder, and a declaration of fewer rungs
is a separate decision (OPS-740).

## Consequences

- shellops declares no key and so plans dev: an unlabelled merge to its
  main tags a dev prerelease, and its clean versions come from promotions
  alone.
- The consumers on the forge release inherit dev the moment they take this
  version; each that wants a release per merge sets `stable` before or
  with that bump (OPS-609).
- `alpha`, `beta` and `rc` are not defaults: a rung above dev is earned by
  the forges it reaches, so a default there would make every merge a
  promotion.
