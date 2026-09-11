# 000023 — A forge shows no SHA its own copy has not run

2026-09-10

## Context

shellops runs on several forges, and its deliverable is the plumbing that
differs between them: an adaptor and a CI entrypoint per forge. A change can
pass everything the box's pipeline runs and break only the GitHub adaptor,
because nothing on the box exercises it. Under ADR 000019 alone that change
reaches the public forges and fails there in public, and the fix has to climb
the ladder again while the public repository stays red.

For a repository whose deliverable is the same on every forge, a Rust CLI or a
site, the box's run is evidence for the others and the problem does not arise.
For shellops it is the whole risk.

## Decision

A forge shows no SHA its own copy has not run. Before a rung's tag exists,
every forge in that rung's set has run the candidate and answered (ADR
000025).

The full suite runs once, on the box. Away from the box a forge runs as much
of the suite as its free allowance carries, and never less than its own
adaptor suite against the real forge and one release verb end to end: the
allowance is the ceiling and the adaptor suite the floor, since the minutes
are what the runs cost and a red adaptor is what they are for. Both hosts
meter a private repository's minutes and give a public one far more, so the
public duo can afford more than the staging duo.

A tag sits on the version record, a commit the box itself does not run, so
the SHA that ran and the SHA that is tagged differ by that record alone. That
is the one difference the rule tolerates, on every forge.

## Consequences

- One primitive serves every hop: wait until a forge carries a SHA, then until
  its run on that SHA has finished, and read the result (OPS-670). The release
  chain's wait for a mirrored tag (OPS-508) is the same primitive.
- shellops gains a Forgejo workflow in place of the deprecated set, a GitHub
  Actions workflow it does not have today, and a context for a GitLab copy
  that is not the box (OPS-672, OPS-675), each sized by the rule above.
- ADRs 000024 to 000027 apply the rule to each forge set.
- A consumer whose deliverable is the same on every forge takes the wait
  without a canary, since its tag build on the forge is the run.
