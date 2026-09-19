# 000017 — An experimental module reaches a consumer only by declaration

2026-09-09

## Context

ADR 000015 lets a module live behind a marked shim on the default branch
while it is experimental, and ADR 000016 lets that pass CI. Consumers vendor
shellops whole, as a submodule, so whatever is on the default branch is in
every consumer's checkout. Presence is unavoidable; reachability is not. A
consumer that pinned a shellops tag for its release chain should not find
an experiment on its import path because a maintainer was mid-thought.

ADR 000004 already says how a consumer declares what it uses: the manifest
is the declaration, an argument overrides it, the environment supplies a
default only where the manifest cannot know.

## Decision

An experimental module, one behind a marked shim, is not importable by
default. The compile step emits it under `.ops/experimental/` rather than
beside the compiled modules, and the importer resolves a module there only
when the consumer's manifest names it under `experimental`, a list of
module paths. An import of an undeclared experimental module fails with a
message naming the module and the manifest key, never with a silent miss.

The declaration is per consumer and per module. shellops's own manifest
declares what its own tests exercise; a consumer declares what it has
chosen to try, and a consumer that declares nothing has an import path made
of compiled modules alone.

When a module is compiled its shim goes and so does its entry under
`experimental/`; a consumer that still lists it gets a warning from the
compile that the declaration is stale, and nothing else changes for it.

## Consequences

- `.ops/experimental/` is tracked like the rest of `.ops/` and holds only
  shims, each with its reason (ADR 000016).
- The manifest schema gains `experimental`, an array of module paths, and
  the importer reads it once at load.
- A pinned shellops tag is, for a consumer that declares nothing,
  exactly its compiled modules; an experiment cannot widen that surface.
- What a consumer reaches, compiled or declared, lives in the submodule's
  own `.ops/`, so a consumer's CI checks the submodule out recursively;
  the creatures base already does, and a consumer that does not gets no
  import path at all rather than a partial one.
- ADR 000015's footprint for an experiment narrows from "reachable by
  import" to "reachable by import where declared".

## Amended 2026-09-18

ADR 000034 withdraws the marked shim this gate rests on, and the gate was
never built: no `.ops/experimental/` and no `experimental` list in the
manifest exist. OPS-1033 takes up how an experiment is marked and how a
consumer reaches one, for the engine that can tell the two apart.
