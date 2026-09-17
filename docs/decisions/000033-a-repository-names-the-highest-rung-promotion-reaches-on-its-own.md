# 000033 — A repository names the last rung the release pipeline mints on its own

2026-09-16

## Context

ADR 000019 makes every rung a tag minted by a merge into main, and ADR 000025
makes a rung earned by every forge it reaches before that tag is minted. Both
say what a hop costs; neither says who opens it. Every hop is a merge request
`ops promote` opens (OPS-520) and a person approves, so a repository whose gate
is green still waits on a person for each of the four hops below stable.

How far that runs unattended is not a property of the ladder. A repository
whose rungs all end at the box can climb to rc on green alone; one whose beta
reaches a customer wants a person at beta. The choice belongs to the
repository, the way `default-channel` (ADR 000029) already lets a repository
pick the track an unlabelled merge plans.

One value rather than a map or a flag. The automation climbs from the bottom
and never skips a rung, so the rungs it owns are always a prefix of the ladder,
and a prefix is named by its top. A map of rungs to who opens each would admit
alpha reviewed and beta automatic, which no repository wants; a flag could not
stop at beta for a repository whose beta reaches a customer. The value sits on
the manifest rather than on the ladder because the default ladder is shared by
every repository that declares none, and each picks its own review floor.

The key ranks nothing and forks nothing: the line is ADR 000019's, one
history with every rung a tag on it, and the key only names the floor below
which nobody opens a hop. Work that is not ready to ship rides inside a
version rather than beside the ladder: a module behind a marked shim reaches a
consumer only by declaration (ADRs 000015 and 000017), a feature behind a flag
ships off, and either graduates by an ordinary merge. Where a feature's own
maturity sits against the rungs is OPS-849's lane, and nothing here forecloses
it, since the key says who opens a hop and nothing about what a version
carries.

## Decision

`manifest.json` carries one key, `auto-promote-until`, named for a rung so
that it widens without a redesign: the last rung the release pipeline mints by
itself. Every rung up to it is proven and tagged with no hand on it, and the
hop past it is a merge request a person approves.

- A hop to that rung or below is the tag pipeline's (OPS-933): once a tag has
  reached every site its rung points at, the pipeline proves the same commit
  as the next rung's candidate and, on green, records and tags the next
  version on main. No merge request is opened. `ops promote` refuses such a
  hop by hand, naming the pipeline that owns it, so there is one way up per
  rung.
- A hop above that rung is a merge request `ops promote` opens and a person
  approves.
- A repository that wants each automatic hop to be a merge request the bot
  opens and lands on the gate alone may declare that form instead (OPS-942).
  None of ours does.
- The values are the rungs, `dev` to `stable`, and `false`. Absent, the key
  reads `stable`: every rung is the pipeline's, and a merge to the default
  branch releases stable once each rung on the way has been earned. `rc`
  stops after the rc tag, so stable is the one hop a person approves. `false`
  opens a merge request for every hop.

shellops declares `rc`. Its dev, alpha, beta and rc hops run as CI/CD, and
stable is the one review it holds.

ADR 000019 stands: what a rung is. ADR 000025 stands for what a rung costs,
earned on every forge it reaches before its tag; its stable rule, the launch
readiness review a person gives, holds on a repository that names a rung
below stable, as shellops does, and is the repository's to waive by naming
`stable`. Only who opens each hop is settled here.

## Consequences

- The key, the reader that validates it and the planner's log of it land with
  OPS-932. The automation that acts on the key is OPS-933, and `ops promote`'s
  refusal lands with the gate it pre-checks (OPS-677).
- Nothing merges below the key, so the rule that a merge into a shared branch
  is a person's stays absolute and the merge guard needs no carve-out. The
  merge-request form of OPS-942 carries its own.
- A repository that declares nothing releases stable from every merge to its
  default branch, each rung proven on the way, and meets a person only where
  it names a rung before stable.
