# ADR.49: .ops/config holds what a project declares, and .ops/lock is what the resolver derives from it, including the seeds, the release record and each feature's certificate

- Status: approved
- Date: 2026-09-30
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/607
- Argued from: https://linear.app/grand-cluster-city/issue/OPS-1459
- Implementation: OPS-1460, OPS-1462, STRATA-222

## Context

`manifest.json` names the project and its ecosystems
([ADR.6@shellops](000006-manifest-declares-ecosystems-once.md)), and also
holds `latest` and `stable`, which the release job writes
([ADR.44@shellops](000044-certification-runs-off-the-trunk.md)).
`ops.lock` pins tools per channel
([ADR.7@shellops](000007-tool-versions-live-in-ops-lock.md)); a person
edits it and it holds ranges such as `latest`, so it is not a lock.
`.envrc` names sibling repositories as commit constants
([ADR.48@shellops](000048-structs-runs-on-silt-and-strata-is-fetched-at-a-pin-on-boot.md)).
`.ops/boot` is the one tracked file under `.ops/`
([ADR.47@shellops](000047-the-compiled-tree-is-derived-on-demand-and-never-tracked.md)),
carrying the seeds
([ADR.35@shellops](000035-an-owners-opx-ids-are-drawn-from-a-seed-its-bundle-carries.md)).

## Decision

`.ops/` takes XDG's shape: config, state and cache.
[ADR.21@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000021-a-repository-carries-boot-config-and-one-lock/adr.md)
names the three; this record is their format.

- `.ops/config/` declares intent, by a person or an agent, in YAML, which SILT reads at boot. `manifest.yaml` is the small set: name,
  description, org, repository, team. `ecosystems.yaml` is what the
  adaptors read. `tools.yaml` is what the process runs and never sources:
  the tool channels, with a range allowed, and dev-time git trees. `imports.yaml` is what the process sources:
  run-time git dependencies, by feature and tier. `features.yaml` is each
  feature, its status and the suites that earn it each tier, gathered from
  the root or beside the code. `secrets.yaml` is the secrets needed and
  their source. `lint.yaml` is `lint.json`.
- `.ops/lock` is derived from `config/` by the resolver, deterministically, and tracked. Its `dependencies`
  key is the resolved graph: every tool at the exact version installed
  and every sibling repository at the commit the resolver chose. Its
  `features` key is the health report of this project's own features, per
  feature the commit last certified and the tier it earned. The pipeline
  writes that report as a note on the certified commit in
  `refs/notes/facts`, and the record copies it into the lock, so main
  never carries it. Beside them, the seeds and the release record, `latest` and `stable`.
- `cache/` holds every build under `compiled/<key>/` and `__compiled__/`
  is the one in use. `.ops/runtime/` is what lives as long as a session:
  what the compiled tree drops, and a daemon's socket and files. All three stay ignored. `.ops/boot` is shellops' template at the pinned version, and hands off to `init`.
- `.envrc` sources `.ops/cache/pins.sh`, derived from the lock; a first boot reads the lock with a fixed-shape awk and no structs verb.
- How a sibling repository is declared and resolved is
  [ADR.50@shellops](000050-a-dependency-is-declared-by-feature-and-tier-and-resolves-to-the-newest-certified-commit.md).

```
.ops/config/manifest.yaml     name, description, org, repository, team        declared
.ops/config/ecosystems.yaml   cargo, node, go, ...                            declared
.ops/config/tools.yaml        what the process runs, never sources            declared
.ops/config/imports.yaml      what the process sources, by feature and tier   declared
.ops/config/features.yaml     each feature, its status, the suites per tier   declared
.ops/config/secrets.yaml      the secrets needed, and their source            declared
.ops/config/lint.yaml         the lint configuration                          declared
.ops/lock                     dependencies: the resolved graph; features:     derived
                              the health report; seeds; latest and stable
.ops/cache/ .ops/__compiled__/ .ops/runtime/                                 ignored
```

Superseded, one line each: ADR.6 and ADR.44 where they name
`manifest.json`, and `.ops/lock` joins ADR.44's version files; ADR.7's
"`ops.lock` is the only place a tool's version is written"; ADR.47's seed in `.ops/boot`; ADR.48's constant in
`.envrc`.

## Consequences

- A tag is an alias for the feature report at that commit. The report is its own, `ops features`, published at promotion, and only an FYI on a merge request.
- Every repository converts once (OPS-1462), with the check that finds
  the old shape
  ([ADR.32@shellops](000032-a-construct-ships-the-check-that-finds-its-hand-written-shape.md)).
