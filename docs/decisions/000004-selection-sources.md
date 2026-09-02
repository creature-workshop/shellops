# 000004 — Selection comes from the manifest, the environment, or an argument

Status: accepted · 2026-09-02

## Context

With one dispatch pattern (ADR 000003), the remaining question is which
adaptor a verb reaches. Today that answer is spelled per facade: an
environment variable for forge and deployment, the manifest's `testing`
block for runners. Each is right for its case and none says why.

## Decision

Selection has exactly three sources, in a fixed order of authority:

1. **An argument** names an adaptor for this call. It always wins.
2. **The manifest** declares what the repo is: its suites, its deploy
   targets, its ecosystems. A registry selects every declared adaptor that
   is registered.
3. **The environment** says where the run is: which forge, which channel.
   It supplies the default when the manifest cannot know the answer,
   because a manifest is the same on every mirror it runs on.

A mode is never global state. `SHELLOPS_FORGE` is the environment source
for the forge registry, not a switch that changes what the forge functions
mean.

## Consequences

- A cross-forge operation (promotion, mirroring) is an argument naming the
  other forge, made against the same registry the ambient forge uses.
- Deployment moves from the environment source to the manifest source
  when it goes n-ary; callers do not change.
- A registry with no manifest declaration and no environment default
  fails on a clear message rather than guessing.
