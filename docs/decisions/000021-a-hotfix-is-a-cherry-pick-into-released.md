# 000021 — A hotfix is a cherry-pick into released, and every move checks provenance

2026-09-10

## Context

A branch that only moves to commits main already has (ADR 000020) still has to
carry a fix between releases. The one failure the one-way rule forbids is work
that originates on a branch and never reaches main: a forced move to the next
release would erase it, silently, because the next release does not contain
it. A rule nobody checks is a discipline; the move needs a test.

## Decision

A hotfix is a merge request into `released` on the box carrying a
`cherry-pick -x` of a fix that landed on main first, planned patch-only and
tagged from the branch. A patch tag is earned as rc and then stable are (ADR
000025): every forge runs the branch's commit, and the review sits on its
merge request. It moves every branch a stable tag moves, and keeps the side
commit reachable after the next release moves past it.

Before every move of every branch, on the box and before anything is pushed
elsewhere, the release job checks provenance: every commit reachable from the
branch and not from the target must carry the trailer the pick wrote, and the
commit that trailer names must be an ancestor of the target. A commit that
fails either test is work that never reached main, and the move is refused
with that commit's SHA. A patch-id comparison is the fallback for a pick whose
conflict resolution drifted from its source.

## Consequences

- The release action carries the check (OPS-673).
- The rest of the hotfix path waits for the first hotfix: a cherry-pick that
  drops the version-file hunks, and patch-only planning for a merge request
  into `released` (OPS-521, OPS-522). Until then a hotfix is a fresh clone and
  a hand-run publish.
- Flow is one way by construction: no branch can hold what main does not
  already hold.
