# 000003 — One dispatch pattern: a registry of named adaptors

Status: accepted · 2026-09-02

## Context

shellops dispatches to interchangeable implementations in three places, and
spells it two ways. The forge facade imports exactly one adaptor, chosen by
`SHELLOPS_FORGE`, and forwards every `forge_<op>` to it. The deployment
facade does the same over `SHELLOPS_DEPLOY_TARGET`. The testing adapter
holds every runner at once in a registry (`testing_register_adapter`), and
`testing_run` dispatches a suite to the runner the manifest names.

The two spellings looked like two patterns, one for "exactly one of these
is active" and one for "several of these apply". They are not. In both, a
verb reaches one named adaptor; the only difference is who chose the name
and how many times the verb runs. Deployment already wants the second
shape: a repo will deploy to more than one target.

## Decision

The registry is the one dispatch pattern. A facade is a registry plus a
selection (ADR 000004) plus verb dispatch, nothing more. The testing
adapter is the reference shape: adaptors register under an id, a verb
dispatches to one adaptor by id, and callers that want "all that apply"
loop over the selected ids.

Forge and deployment are registries whose selection happens to yield one
id today. Their facades keep their names and callers keep their surface;
what changes is that no facade imports "the one adaptor" at load time.

## Consequences

- Deployment goes n-ary by changing its selection, not its mechanism.
- A new dispatch surface (lint, install; OPS-420) starts from the testing
  adapter's shape rather than from the forge facade's.
- The forge facade's load-time import of a single adaptor is a defect
  against this decision, fixed alongside ADR 000005.
