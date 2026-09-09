# 000009 — The engine compiles the structural contracts

Status: proposed · 2026-09-09

## Context

A structural contract is an outer function, `@<kind>.<id>()`, whose inner
`@<role>` functions an interpreter re-homes under flat names: `@runner.bats`
becomes `bats_run_selected` and its siblings. Today that re-homing happens at
runtime, in bash: `interpreter/discovery.sh` snapshots the function namespace
with `declare -F`, calls the outer function, and `eval`s each new function
under its flat name. Every kind (op, type, runner) is its own wrapper and
binder over one generic core, a runner file registers itself with a tail
line rather than being found, and the file cannot be made POSIX because the
technique is not.

The engine already compiles `.ops` sources to POSIX sh (`engine/`: parser,
lowering, `opgen`, `posix`). Reading a plugin file, checking its roles and
emitting flat functions is the same kind of work, done in the other half of
the tool.

## Decision

The engine compiles the structural contracts, and it does so by lowering them
into the IR it already has. Every IR node is `{ role, payload }` with an
optional `name`, so a contract is:

    { role: "kind", name: "runner", payload: [
      { role: "plugin", name: "bats", payload: [
        { role: "run_selected", payload: <the function's body> },
        { role: "run_all",      payload: <the function's body> },
        ...
      ] },
      ...
    ] }

The kind is a parent role and the plugin's id is the name of a node in its
payload; each contract function is an OPX role in turn, so the word means
one thing on both sides.

How a function's body and a plugin's imports are carried is ADR 000012: the
body as opaque text with its provenance, the imports as `import` roles. A `contracts` step scans `lib/**/*.<kind>.op.sh`,
lowers each `@<kind>.<id>()` to that tree, and the existing POSIX emitter
writes the flat functions: `<id>_<role>` for runners, `<id>_release_<role>`
for release, `__op__<prefix>__<role>` for ops. The lowered tree is also the
registry document the shell side queries, with no second format.

A kind is a declaration in the engine, not code: which roles its payload
may hold, which are required, and how the emitter names them. Adding a kind
adds a declaration and no loader. A contract missing a required role, or
carrying one the kind does not declare, is an `engine/errors` diagnostic
naming kind, id and role, raised when the plugin is compiled rather than
when it is first called.

The shell side imports what the emitter writes and introspects nothing. A
`*.op.sh` file is engine source, never a shell module: `import` refuses one
with a message naming the compiled file. How an import finds a module once
some modules are compiled and some are not is ADR 000013: every import
resolves through `.ops/`, which the compile step keeps complete. A compiled
kind opens with the `import` lines its plugins declared, and those resolve
the same way.

## Consequences

- `interpreter/discovery.sh` shrinks to an import of the emitted file; its
  wrappers, binders and namespace snapshots go, and OPS-281 closes with them.
- Runner plugin files lose their registration tails; being in the tree under
  the kind's suffix is what registers them.
- The release kind (ADR 000008) is declared, never hand-loaded, and is the
  first kind added this way.
- `ops compile`, parked until the IR contract had a consumer, has one.
- The importer refuses `*.op.sh`; what else it does is ADR 000013's. The
  registries name the plugin files they load today and will name the
  compiled kinds instead; nothing globs.
- Because a plugin's imports are `import` roles and its bodies carry their
  provenance, a compiled pipeline can later carry only the library it
  reaches and run with no submodule present. That is a decision of its own,
  not taken here.
- Where the emitted output lives, and how the engine reaches a machine that
  commits a plugin, are the subject of ADR 000010.
