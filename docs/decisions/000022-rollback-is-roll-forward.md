# 000022 — Rollback is roll-forward

2026-09-10

## Context

The branches of ADR 000020 move by forced push, which makes moving one
backward as easy as forward, and every surface a release reaches has its own
way of pulling one. OPS-516 ruled roll-forward for the Rust CLIs; shellops
needs the same said of its branches.

## Decision

A bad release is followed by a fix on main and a promotion. The fix may be a
revert commit, which undoes the change while the history keeps it, so a
rollback is still one merge away; what it is never is a branch moved
backward. Pulling a release from a surface, a yank, a tap commit reverted, a
release flipped to prerelease, is a manual act on that surface and never the
pipeline's.

## Consequences

- There is no rollback job. `ops promote` is the only way forward, and a
  revert climbs the ladder like any other fix.
- A backward move would fail the provenance check of ADR 000021 in any case,
  since the older commit has descendants the branch would lose.
