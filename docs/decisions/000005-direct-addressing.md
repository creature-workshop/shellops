# 000005 — Every adaptor is addressable by name

Status: accepted · 2026-09-02

## Context

The forge facade imports only the selected adaptor, so the other forge's
functions are absent from the process; targeting it means importing its
file directly, outside the facade. `actions/` has `deployment` and `forge`
entrypoints but no `vercel`, `gitlab`, or `forgejo` ones. A caller who
knows exactly which adaptor it wants has no supported way to say so.

Both axes of a CI pipeline need that. A pipeline assembled by tool
(`node`, `vercel`, `gitlab`) calls adaptors by name; a pipeline assembled
by concern (`test`, `deploy`) calls the registry and lets selection choose.
Both must reach the same code (ADR 000004's argument source).

## Decision

Every registered adaptor is callable under its own name, at every surface
shellops exposes: its `<adaptor>_<op>` functions are importable without
the facade, and `actions/<adaptor> <verb>` exists beside
`actions/<registry> <verb>`. The registry entrypoint dispatches to those
same named entrypoints; it never has behavior of its own that the named
path lacks.

## Consequences

- `actions/vercel`, `actions/gitlab`, and `actions/forgejo` are added;
  `actions/deployment` and `actions/forge` become dispatchers over them.
- The forge facade registers every adaptor and selects at call time.
- A CI surface may compose either axis from the same entrypoints, so a
  by-concern job and a by-tool job produce identical runs.
