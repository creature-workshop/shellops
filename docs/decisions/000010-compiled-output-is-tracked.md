# 000010 — Compiled output is tracked in .ops; commit compiles, load imports

2026-09-09

- Status: superseded by [ADR.47@shellops](000047-the-compiled-tree-is-derived-on-demand-and-never-tracked.md)

## Context

Once the engine compiles the structural contracts (ADR 000009), something has
to run it, and its output has to reach every place a plugin is used. Those
places are consumer pipelines, which vendor shellops as a submodule and carry
no Rust toolchain, and a shellops developer's shell.

Three homes for generated files exist and each means something: `.opcache/`
is the tooling cache, keyed by ops.lock and carried between CI jobs;
`.ops/` is what shellops generates rather than what a human edits, ignored
today and holding per-run test metrics; `ops` is the entrypoint file, so a
directory of that name cannot exist beside it.

## Decision

Compiled output is tracked, in `.ops/`. Commit compiles: the pre-commit hook
runs the engine over the plugin sources and stages what it emits, so a broken
contract cannot be committed and the tracked output never lags its source.
Load imports: at runtime the shell side imports `.ops/` and compiles nothing.
CI runs the compile with a check flag and fails on drift.

Each layer compiles its own. shellops ships its compiled contracts inside the
submodule; a consumer's own plugins compile into the consumer's `.ops/`.

Only the compiled output is tracked. The tooling cache and the per-run
metrics live beneath `.ops/` too (ADR 000011), under a nested ignore. A
`.gitattributes` entry marks `.ops/` as generated so review diffs collapse.

The engine reaches a machine that commits a plugin the way any tool does
(ADR 000007): as the prebuilt tarball the release attaches to each shellops
tag, installed by `cli/install` at the version ops.lock pins. A pipeline that
only runs plugins installs nothing.

## Consequences

- `.ops/` leaves `.gitignore`; what ADR 000011 puts beneath it stays ignored.
- The engine joins ops.lock as a tool, with an installer that fetches the
  tagged tarball, and `cli/install engine` is what a plugin author runs once.
- A merge that changes a plugin carries its compiled output in the same
  commit, reviewed as generated.
- A consumer pipeline needs no Rust toolchain, on any job.

## Amended 2026-09-18

ADR 000038 makes the tracked output one file per owner, `.ops/@`, a POSIX
shell program that writes the compiled tree back; the tree itself is what
that file unpacks to, derived and ignored. Commit still compiles and load
still imports, through the tree the first shell lays down.
