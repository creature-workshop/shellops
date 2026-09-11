# 000019 — Rungs are tags, and a release is a rebuild from its tag

2026-09-10

## Context

shellops releases through a ladder its own tooling already walks: dev, alpha,
beta, rc and stable, each a version that suggest-version plans from the labels
on a merge into main and that create-release tags on the merge. The tag
pipeline builds the release from the tag. OPS-516 ruled this path for the Rust
CLIs on 2026-09-07. Nothing in this repository says which branch code lands
on, what a rung is, or what a version's identity is, and the decisions that
follow all lean on those three.

## Decision

One line of history. `main`, on the private GitLab, is the only place code
lands. A merge into it carrying `meta/promote` moves the version one rung, one
carrying `meta/release` moves it to stable, and an unlabelled merge falls back
to the next dev.

Every rung is a tag, and every tag is a rebuild from that tag; nothing carries
forward from one rung to the next. The tag, the lockfile and the pinned
toolchain are the identity of a release. Each rung reaches a set of forges,
and ADR 000020 says which.

## Consequences

- `ops promote` opens the labelled merge request (OPS-520), so a promotion is
  a reviewed merge and never a tag pushed by hand.
- Every surface reads a rung off the tag alone, and the branches of ADR 000020
  follow tags and never lead them.
- A consumer of the creatures catalog takes the same ladder as it is; what
  varies per consumer is which surface opens at which rung.
