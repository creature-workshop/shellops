# 000026 — The staging duo runs a beta before the public hosts show anything

2026-09-10

## Context

gitlab.com and github.com are the public face of shellops, so a red build on
either is public. Under ADR 000023 each has to run a SHA before it shows it,
and the public repository cannot be where that run happens. A private
repository on each host is not a third development forge, which would be
Forgejo at hosted prices; it is the one place to run that host's surface where
a failure is not public. Both hosts meter a private repository's minutes,
and that allowance is what sizes the run there (ADR 000023).

## Decision

The staging duo is a private repository on each public host. The promotion
pipeline pushes a beta candidate to `candidate` on each, waits for the smoke
run and cross-reports the result; beta is minted on green and `main` moves to
it (ADR 000025). An rc candidate runs here the same way, since rc needs
everything beta needs; stable runs no candidate anywhere. The staging duo
receives candidates and promoted SHAs only and publishes nothing.

## Consequences

- Two repositories and a fine-grained token per host, scoped to the private
  and the public repository (OPS-674); a workflow per host, triggered by
  `candidate` (OPS-675). The GitLab entrypoint gains a context for a copy of
  shellops on gitlab.com, so it runs its share and not the box's whole
  pipeline.
- The staging duo's runs are part of the price of beta under ADR 000025.
