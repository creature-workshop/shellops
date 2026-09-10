# 000014 — A role's signature is declared on the kind, not carried by the body

Status: proposed · 2026-09-09

## Context

ADR 000012 carries a contract function's body as opaque text with its doc
block beside it. The doc block says, in prose, what the function takes,
what it prints and when it fails; nothing checks it, and every plugin of a
kind restates it for the same role.

Ops already have the other shape. An op declares its inputs and outputs
with `@in.<type>` and `@out.<type>`, the registry records them per op as
`params` and `returns` descriptors (`{ type, array, optional }`), and the
engine type-checks call sites against them. What an op may fail with is the
error catalog's business (`engine/errors`, keyed error codes), not a
sentence in a comment.

## Decision

A role's signature belongs to the kind's declaration, not to any plugin.
For each role a kind declares, the declaration carries the same descriptors
the registry gives an op: `params` (name, type, array, optional), `returns`,
and `raises`, the set of error keys from the catalog the role may fail with.
Every plugin's role is checked against that signature when it is compiled:
a body is opaque, so the check is on what surrounds it, the call sites the
engine can see and the arity the emitted wrapper enforces, and a plugin that
raises an error key its role does not declare is a diagnostic.

The doc leaf (ADR 000012) stays prose: it says what a role means, and the
signature says what it takes and gives. Help text is assembled from both,
so a `Usage:` line is generated, never written.

## Consequences

- The kind declarations in the engine grow a signature per role; the
  runner, op and type kinds are transcribed from what their contracts say
  today, and the release kind (ADR 000008) is declared with one from the
  start.
- The registry document a compiled kind produces carries the signatures, so
  a consumer can ask what any role takes without reading a plugin.
- Doc blocks lose their `args:` and `Usage:` sections over time; comment-lint
  flags a hand-written one once the generated form exists.
- Pre- and post-conditions beyond types, a value's range or a file that must
  exist, are not declared here; if they earn a place it is a later decision.
