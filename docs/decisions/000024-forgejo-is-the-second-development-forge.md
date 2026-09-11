# 000024 — Forgejo is the second development forge, its run cross-reported

2026-09-10

## Context

Forgejo holds a copy of shellops and a set of workflows nobody maintains.
Under ADR 000023 it has to run every SHA it will show, and the question was
whether a red run there should stop the dev tag. Ruled 2026-09-10: it should
not, but every merge kicks the run off and its result comes back to where the
merge is read.

## Decision

The box's GitLab and Forgejo are the internal duo, the development
environment. Every merge to main is mirrored to Forgejo and runs there. The
main pipeline waits for that run and records its result as a commit status on
the merged SHA, red or green with the run's link. The job allows failure: a
red run across the street does not stop the dev tag, though alpha is not
earned until it is green (ADR 000025). The same cross-report records each
further forge's run as a candidate reaches it.

A red run files a fix-it ticket under KTLO, one per forge and workflow while
it stays red, so a failure that stops nothing still has an owner.

## Consequences

- A push mirror from GitLab to Forgejo, updated on every merge (OPS-671), and
  the smoke workflow (OPS-672).
- The cross-report job on the main pipeline and on each promotion, filing
  the ticket on red (OPS-682).
- A Forgejo outage delays nothing but the report and the next alpha; a dev
  merge never waits on it.
