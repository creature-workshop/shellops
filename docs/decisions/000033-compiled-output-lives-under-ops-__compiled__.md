# 000033 — Compiled output lives under .ops/__compiled__, mirroring the library path

2026-09-16

## Context

ADR 000010 tracks compiled output in `.ops/`, and ADR 000011 puts the
tooling cache and the per-run metrics beneath the same folder, ignored. In
a consumer `.ops` is also where the shellops submodule mounts. The first
compiled files, the type plugins the awk lowering writes ahead of the
engine, would have sat at `.ops/lib/...`, beside `cache/` and
`testing-metrics/`, with nothing but their names keeping generated code
apart from what a job caches or records.

## Decision

Compiled output lives one level down, under `.ops/__compiled__/`, named so
the folder reads as generated and not for hands, the way a leading `__`
marks a private name (ADR 000031), while being tracked all the same. It
mirrors the library path: `lib/structs/types/int.type.op.sh` lowers to
`.ops/__compiled__/lib/structs/types/int.type.sh`, and a consumer's
`lib/types/seconds.type.op.sh` to its own `.ops/__compiled__/lib/types/
seconds.type.sh`. `.ops/__compiled__/` is the tracked, generated tree, marked
generated for review; everything else under `.ops/` keeps its meaning.

A caller names what it loads by the library path, as an import names a
module (ADR 000013), and the loader places it: `@load_types
"$SHELLOPS_DIR/lib/structs/types"` reads
`$SHELLOPS_DIR/.ops/__compiled__/lib/structs/types/`, the owner being whichever
of `$SHELLOPS_DIR` and `$PROJ` the path sits under. When `import` gains its
root swap the same spelling resolves through it and no caller changes.

## Consequences

- `ops compile` writes under `.ops/__compiled__/`, the pre-commit hook stages
  that folder, and the drift check reads it.
- `.gitignore` names `.ops/cache/` and `.ops/testing-metrics/` and nothing
  else under `.ops/`; `.gitattributes` marks `.ops/__compiled__/**` generated;
  lint leaves `.ops/` out.
- ADR 000013's `<owner>/.ops/<path>` reads `<owner>/.ops/__compiled__/<path>`
  from here on.

## Amended 2026-09-18

ADR 000034 makes the tree the owner's bundle, `.ops/@`, unpacks to, and
names it for that: `.ops/__unp@cked__/`, derived and ignored, mirroring the
library path as before. The bundle is the tracked, generated file;
`.gitattributes` marks it, and `.gitignore` names the tree.
