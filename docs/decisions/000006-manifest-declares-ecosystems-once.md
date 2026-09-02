# 000006 — The manifest declares a repo's ecosystems once

Status: accepted · 2026-09-02

## Context

Selection from the manifest (ADR 000004) needs the manifest to say what
the repo is. Today it says so per registry: `testing.suites` implies vitest
and therefore node, `build-targets` implies rust. A lint registry and an
install registry (OPS-420) would each add a block saying "node" again, and
three spellings of the same fact can disagree.

## Decision

`manifest.json` carries one top-level declaration of the repo's
ecosystems. Every registry that selects by ecosystem reads it. Per-registry
blocks keep only what is specific to that registry: which suites, which
deploy targets. They do not restate the ecosystem.

## Consequences

- The manifest schema gains the declaration; the schema drift guard covers
  it like any other block.
- A CI surface that cannot inspect the tree (a job condition evaluated
  before checkout) reads this declaration instead of sniffing for
  `package.json` or `Cargo.toml`.
- A registry finding an ecosystem declared but no adaptor registered for
  it fails on a clear message.
