# 000015 — A shim is the shape of a module the engine does not yet know, and it stays

2026-09-09

## Context

ADR 000013 keeps `.ops/` complete by emitting a one-line shim for every
module the engine does not compile, so the importer has one root while the
library moves across piece by piece. That leaves a question for the day the
move is done: when every module under `lib/` is either compiled or dropped,
does the shim generator retire, or does it stay?

A new module is in the same state a legacy one is in during the move: it
exists as shell before the engine has a kind for it. Writing a module first
and lowering it once its shape is known is how the library has grown so
far, and nothing about the compile step changes that order.

## Decision

The shim stays, as the shape a module has before the engine knows it. A
module may live behind a shim indefinitely while it is experimental, and
the compile step never refuses to emit one.

What changes when the library has moved across is the drift check, not the
mechanism. Until then it asks that every module have a shim or compiled
output. After, it asks that every shim say why it is one: a marker in the
module names the experiment or the ticket, and a shim without one is a
drift failure, so a leftover cannot hide among the deliberate.

## Consequences

- No "legacy" mode and no removal ticket for the shim generator; the
  transitional form and the experimental form are one form.
- The compile step gains a marker convention for a deliberately shimmed
  module, and the drift check gains its second phase, flipped by a setting
  in the engine once the last legacy shim is gone.
- Whether an unmarked shim is a warning or a failure depends on where the
  compile runs; ADR 000016 makes that a setting with a default per context.
- A module under a shim is not in the registry document and has no
  signature (ADR 000014), and it is reachable only where a consumer has
  declared it (ADR 000017); a consumer that declares nothing never meets
  an experiment on its import path.

## Amended 2026-09-18

ADR 000038 withdraws the shim: a module the engine has not compiled is
imported from its own file, and nothing marks one an experiment. What
marks an experimental module, and how a consumer declares one it reaches,
is OPS-1033, for the engine that can tell an experiment from a module it
has not reached.
