# 000027 — The public duo receives only promoted refs, pushed and never mirrored

2026-09-10

## Context

A push mirror copies the repository. The only filter a hosted mirror offers is
protected branches, and main is protected, so a mirror carries main and with
it every SHA that never passed the staging duo of ADR 000026. The Rust CLIs'
initiative says the source is push-mirrored to GitHub; for shellops that line
is amended.

## Decision

At rc the promotion pipeline pushes the candidate to `candidate` on the public
repository on each host, where the public duo runs it; rc is minted on green,
the tag is pushed and `preview` moved (ADR 000025). At stable nothing runs:
the tag is pushed and `main` moved, the rc's run standing for a SHA that
differs from it by the promotion's own commits alone. The branches move with
force, since they are force-moved everywhere. Nothing else reaches the public
duo; main on the box never leaves it. A second run on the same tag is a no-op,
and the same tag at a different SHA is an error.

## Consequences

- The publish action on the tag pipeline (OPS-676).
- A hand refresh of a public repository carries rc and stable tags and never
  main (OPS-643).
- A consumer whose deliverable is the same on every forge may keep a mirror;
  the pushed refs are shellops's answer to its own risk.
