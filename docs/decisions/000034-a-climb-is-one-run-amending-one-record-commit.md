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

The climb rewrites one record commit per rung. The dev release commit is the
climb's record. When a rung is earned, the climb rewrites that commit in
place with the rung's version. The rewritten commit keeps the same parent and
the same tree outside the version files. The climb then force-pushes main
with a lease on the commit it last wrote, and the rung's tag lands on the
rewritten commit.

The lease is the stop. If a merge landed on main while the climb ran, the
lease fails, the climb ends clean at the rung it had, and that merge's own
dev tag starts a new climb from the new tip. Nothing is replanned onto the
moved line. dev is the floor: the merge's own release job mints it, and no
climb rewrites it, so a commit at the head of main is always allowed to earn
dev before anything new merges in.

A rung's tag keeps its commit. When a rung is rewritten, the tag below it
stays on the commit that was proven, reachable from the tag and off the
line. That commit is the exact tree the rung earned, with a manifest that
says which rung, and a rebuild from the tag rebuilds it. The forges' rung
branches move to the top commit as promote runs; only the tags hold the
rungs below, which is what tags are for.

Provenance gains a third way to vouch for a commit. Before a branch moves,
ADR 000021 checks every commit the branch holds that the target does not.
Today a commit passes in two ways: it carries a cherry-pick trailer, or the
target carries the same patch. A rewritten record has neither. So a commit
also passes when the target holds a commit with the same parent and the same
tree outside the version files. That commit is an earlier draft of one the
target already has. !445 added this tree comparison for the stable hop; now
it guards every branch move.

The queue rebases onto the record commit's parent. Main is history plus at
most one record commit at its tip. The release job marks the record with a
trailer, so a reader can tell it apart from a merge. The record's parent is
the last real merge. It never moves during a climb, so a rebase onto it is
never invalidated by a rung. When a tip differs from a tested base only in
the version files, the tested base still counts as tested: the rebase costs a
push and no rerun. A merge lands on top of whatever record stands. That
freezes the record into history with its tags, and the release job writes a
fresh record on top.

Main on the box accepts a force-push from the bot alone, and only under a
lease. The merging rule names the release job's leased rewrite of its own
record as the one rewrite of main. The lease makes the rewrite atomic. The
rule that nobody rewrites history by hand stands.

ADR 000019 stands for what a rung is, with one change: a rung is a tag on
the climb's record commit, and the commits below the top of a climb sit off
the line under their tags. ADR 000021 stands, with the third vouch. ADR
000025 stands for what a rung costs, and ADR 000033 for who opens a hop.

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
