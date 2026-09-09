# 000011 — The tooling cache lives under .ops/cache

Status: proposed · 2026-09-09

## Context

shellops keeps two managed folders at a checkout's root. `.opcache/` holds
what `cli/install` provisions: the tools home the CI cache carries between
jobs, keyed by ops.lock, and the environment fragment `.envrc` sources so a
job step finds what an installer put on PATH. `.ops/` holds what shellops
generates rather than what a human edits, per-run test metrics today and
compiled output once ADR 000010 lands. Neither location was decided; each
was the first name that fitted, and a consumer's `.gitignore` carries both.

## Decision

Everything shellops manages in a checkout lives under `.ops/`. The tooling
cache moves to `.ops/cache/`: the tools home becomes `.ops/cache/tools`, the
environment fragment `.ops/cache/env.sh`, and the CI cache path `.ops/cache/`.
`.ops/testing-metrics/` stays where it is. Both are ignored beneath `.ops/`,
which is otherwise tracked.

The move lands on its own, before any compiled output arrives: the tools
home is already a variable (`SHELLOPS_TOOLS_HOME`), so the change is its
default, the fragment's path, the CI presets, the base template in creatures
and the consumers' ignore rules. A stale `.opcache/` in a working tree is
left alone; nothing reads it, and the next `cli/install` populates the new
home.

## Consequences

- `.gitignore` in shellops and every consumer names `.ops/cache/` and
  `.ops/testing-metrics/` in place of `.opcache/` and `.ops/`.
- The CI cache key and paths change once, in the shellops presets and the
  creatures `shellops-base` template; a consumer's first job after the bump
  provisions from scratch and warms the new cache.
- OPS-622 is the implementation; ADR 000010 builds on the folder this
  leaves behind.
