# 000013 — Imports resolve through .ops, and .ops is complete

2026-09-09

## Context

Once the engine compiles the structural contracts into `.ops/` (ADR 000009,
ADR 000010), a module can exist in two forms: its source under `lib/`, and
what the engine emitted from it. Today `import` takes a literal path under
`$SHELLOPS_DIR` or `$PROJ` and sources it; nothing decides between forms
because there is one. As more of the library passes through the engine, a
caller will need something that lives only in `.ops/`, and then the importer
either checks two roots in some order, or every import goes through one root
that holds everything.

Two roots with an order is a shadowing rule, and a shadowing rule is a bug
waiting for the case it did not consider: a stale compiled copy, a source
edit that is not seen, a module that moved.

## Decision

Imports resolve through `.ops/` only. An import names a module by its
library path, `lib/<module>/<file>.sh`, and the importer sources
`<owner>/.ops/<that path>`, where the owner is the checkout the module
belongs to: `$SHELLOPS_DIR` for the library, `$PROJ` for a consumer's own
modules. Source under `lib/` is never sourced directly.

`.ops/` is complete by construction. The compile step emits, for every
module under `lib/`, exactly one of: the compiled module, when the engine
lowered it; or a shim, one line that sources the module's source file, when
it did not. A module is present in `.ops/` before anything can import it,
and the tree in `.ops/` is the whole set of what a checkout can import.

A shim is the transitional form, not a second mechanism. When a module is
compiled, its shim is replaced by its output and no importer changes; when a
compiled pipeline later carries its own copy of what it reaches (OPS-623),
the copy stands where the shim stood, and still no importer changes.

## Consequences

- `import` gains the root swap and nothing else; the literal paths in every
  caller keep their spelling, since the path names the module and the
  importer places it.
- The compile step's output includes a shim per uncompiled module, tracked
  with the rest of `.ops/` and drift-checked with it; a module added under
  `lib/` without recompiling is a drift failure, not a silent miss.
- An edit to an uncompiled module is live at once, since its shim sources
  the file; an edit to a plugin is live after `ops compile`, which the
  pre-commit hook runs.
- Nothing may import a `*.op.sh`: the shim generator skips them and the
  importer refuses the suffix, per ADR 000009.

## Amended 2026-09-18

ADR 000038 withdraws the shim. `import` sources a library module's compiled
copy when the tree holds one and the module's own file otherwise, one
builtin test per import, so a module the engine has not compiled needs no
file standing in for it. The tree is complete once the owner's bundle is
unpacked, and holds engine output alone.
