# ADR.47: The compiled tree is derived on demand and never tracked, and .ops/boot is the one tracked file under .ops

- Status: approved
- Date: 2026-09-25
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/577
- Implementation: OPS-1370, OPS-1371, OPS-1373, OPS-1374, the milestone "The compiled tree is derived, never tracked" on Layer 0

## Context

[ADR.10@shellops](000010-compiled-output-is-tracked.md) tracks compiled output so a consumer pipeline
compiles nothing, on the premise that a pipeline carries no Rust toolchain.
[ADR.38@shellops](000038-the-compiled-tree-ships-as-one-file.md) packs that output as one file, `.ops/@`, and
[ADR.39@shellops](000039-help-and-the-reference-are-two-renderings-of-one-tree.md) fills it with a tree per module, so any edit
under `lib/` rewrites most of it, and it is marked binary. The queue
rebases the head ([ADR.6@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000006-the-scheduler/adr.md)); a
conflict returns it to review, and the shepherd's recompile-and-force-push
restarts the landing run.

```
measured on main, 2026-09-18 to 09-25, at 0.66.0-dev.102
.ops/@               283 module trees, 4 lowered type plugins, opx.seed; 803 KB
merges rewriting it  24 of 39; docs/reference/** 8 of 39
one small fix        rewrote 83% of the bundle's 6230 lines
ops compile          3.2 s from scratch, awk alone; unpacking the bundle 0.5 s
```

The compile is awk; the Rust engine is worked towards (P-OPS-29) and a
binary is a fall-forward (OPS-1197). Only the seed
([ADR.35@shellops](000035-an-owners-opx-ids-are-drawn-from-a-seed-its-bundle-carries.md)) cannot be rebuilt.

## Decision

- The compiled tree is derived. Nothing under `.ops/` is tracked but
  `.ops/boot`.
- `.ops/boot` is the bootloader: the owner's seed as a constant and the
  hand-off, a few lines of POSIX sh that make shellops present as the
  repository pins it and exec shellops' `init`, which installs, compiles
  and leaves `ops` on the path. A clone runs it once; a CI component
  runs it for every consumer. `init` writes it as it writes the
  dispatchers, and rewrites it only when its shape drifted,
  keeping the seed. The draw of [ADR.35@shellops](000035-an-owners-opx-ids-are-drawn-from-a-seed-its-bundle-carries.md) stands: one seed
  per owner, minted once and kept.
- The tree is `.ops/__compiled__/` ([ADR.37@shellops](000037-compiled-output-lives-under-ops-__compiled__.md)) and carries
  its **source key**, a checksum over the index entries of the compile's
  sources. A checkout with no index compiles when asked.
- `.envrc` keeps the tree current after the boot: on a mismatch it
  takes `.ops/cache/compiled/<key>/` if present, else compiles into it, and
  places the tree by rename. Import still prefers a module's compiled copy
  to its source ([ADR.38@shellops](000038-the-compiled-tree-ships-as-one-file.md)).
- The tree rides the CI job cache under `.ops/cache/`; a miss costs one
  compile.
- `ops compile` writes it by hand. The pre-commit compile, the drift check,
  the bundle and its packer go.
- Docgen happens after the merge: `docs/reference/` leaves git, `ops docs`
  writes under `.ops/reference/`, and the trunk's job after a landing keeps
  the render as an artifact the README links by ref; nothing commits to the
  trunk ([ADR.3@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000003-the-trunk-moves-once/adr.md)).
- A binary the tree may one day carry is fetched from the release by
  `.ops/boot`, never compiled by a consumer.

## Consequences

- No merge request carries generated output, so a rebase conflicts only
  where two changes meet in source, and the shepherd's bundle carve-out
  retires.
- A consumer changes its pin and takes the component; shellops compiles
  itself on the first boot.
- A shell after a pull that touched `lib/` compiles once, about three
  seconds.
- A lost tree costs a compile; a lost `.ops/boot` changes every OPX id.
- [ADR.10@shellops](000010-compiled-output-is-tracked.md), [ADR.35@shellops](000035-an-owners-opx-ids-are-drawn-from-a-seed-its-bundle-carries.md) and
  [ADR.38@shellops](000038-the-compiled-tree-ships-as-one-file.md) are superseded; what each keeps is above.
- OPS-1057, OPS-1064 and OPS-1323 are moot.
