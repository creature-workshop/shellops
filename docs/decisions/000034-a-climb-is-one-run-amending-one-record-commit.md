# 000034 — A climb is one run that amends one record commit, and main moves once per merge

2026-09-18

## Context

ADR 000033 hands every rung up to `auto-promote-until` to the release
pipeline, and OPS-933 built it as a chain: a tag's pipeline proves the next
rung, records the next version in a commit on main, tags that commit, and
the new tag's pipeline hops again. The first climb, on 2026-09-18 after
shellops!445, showed what the chain costs. A climb from dev to rc adds three
version-record commits to main after the merge's own, one per hop, and each
takes a tag pipeline plus the wait on the forges it reaches, about an hour
end to end.

Two things follow from main moving three times per merge. A merge landing
mid-climb ends the climb, since the hop refuses a line that has moved off its
tag; that is right, because the newest tree is the one worth proving, and the
merge's own dev tag climbs from there. But every merge request rebased onto
main goes stale on each hop, and the queue (OPS-981) rebases the head on every
move, so a climb costs three rebases and three reruns of work the queue had
already tested. That cost lands on the queue, not the ladder, and the ladder
put it there.

The record commit is the version's record (ADR 000019, ADR 000029): a commit
touching version files alone, whose message names the merge requests the
release covers, with the tag on it. Three of them per climb is three copies of
one record, each one rung older than the next.

Stacking every rung's tag on the one dev commit was weighed and set aside. It
keeps main still, but the tree under an rc tag would then say dev, and every
consumer of the manifest version, the build, the release notes, sync-manifest
and the stable hop, would have to read the rung from the tag instead. That
spreads the cost through every reader of the version. Rewriting the one
record commit keeps the tree true at every tag and puts the cost in one
place, the rewrite itself.

## Decision

A climb is one run. The dev tag's pipeline hops every rung up to the key in
one job, proving the same commit as each rung's candidate in turn (ADR
000025), and the tag pipelines above dev carry promote alone, moving the
rung's branches to the tag.

The climb amends one record commit per rung. The dev release commit is the
climb's record. Each rung earned rewrites it in place with that rung's
version, the same parent and the same tree outside the version files, and
force-pushes main with a lease on the commit it last wrote. The rung's tag
lands on the rewritten commit. The lease failing is the stop: a merge landed
on main under the climb, the climb ends clean at the rung it had, and that
merge's own dev tag climbs from the new tip. Nothing is replanned onto the
moved line. dev is the floor: it is minted by the merge's release job and no
hop rewrites it, so a merge always earns dev whatever lands after it.

A rung's tag keeps its commit. When a rung is rewritten, the tag below it
stays on the commit that was proven, reachable from the tag and off the
line. That commit is the exact tree the rung earned, with a manifest that
says which rung, and a rebuild from the tag rebuilds it. The forges' rung
branches move to the top commit as promote runs; only the tags hold the
rungs below, which is what tags are for.

Provenance is tree equality outside the version files on a shared parent. ADR
000021's test asks that every commit the branch holds and the target does not
be vouched for by a cherry-pick trailer or a matching patch. A rewritten
record commit carries neither, so a third vouch is added: a side commit whose
parent the target holds and whose tree equals a target commit's tree outside
the version files is work the target already has. !445 added this comparison
for the stable hop; it now guards every move.

The queue rebases onto the record commit's parent. Main is history plus at
most one record commit at its tip, told by the trailer the release job writes.
The parent of that commit is the last real merge, which never moves during a
climb, so no rebase is invalidated by a hop. A tip that differs from a tested
base by version files alone is still tested, so a rebase onto a moved record
costs a push and no rerun. A merge lands on top of whatever record commit
stands, which freezes that commit into history with its tags, and the release
job writes a fresh record on top.

Main on the box accepts a leased force-push from the bot alone, and the
merging rule names the release job's leased rewrite of its own record commit
as the one rewrite of main. A rewrite is atomic by the lease; the rule that
history is never rewritten by hand stands.

ADR 000019 stands for what a rung is, amended in one respect: a rung is a
tag on the climb's record commit, and the commits below the top of a climb
sit off the line under their tags. ADR 000021 stands, with the third vouch.
ADR 000025 stands for what a rung costs and ADR 000033 for who opens a hop.

## Consequences

- The provenance widening lands first (OPS-1030): it only widens what passes,
  and ancestry still holds for every move made today.
- The one-run hop lands on it (OPS-1031), with the branch setting on the box
  and the merging rule's carve-out in agents.
- The queue's primitives, the record commit at a tip and version-only drift,
  land in the release library (OPS-1032), and OPS-981 reads them when the tick
  lands.
- A climb interrupted by a merge leaves its rungs tagged and main one commit
  ahead of the merge, as today; what changes is that an uninterrupted climb
  leaves one commit on main rather than three.
- A hand hop for a tag main has moved past is still refused, on every path.
  A rung is earned on the line, and a fix for a tag the line has left is a
  hotfix (ADR 000021).
