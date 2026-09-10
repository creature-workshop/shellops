# 000018 — An ecosystem's manifest block is its own, and shares only `path`

Status: proposed · 2026-09-09

## Context

The manifest declares a repository's ecosystems once (ADR 000006), under
`ecosystems`, keyed by adaptor id, and each adaptor describes its own block
(ADR 000008). Neither decision says what a block holds, or what one
ecosystem's block must have in common with another's. The first block,
cargo's, was written into the manifest schema by hand with `path` and
`workspace`; a second ecosystem would write its own with nothing to say
which of those to copy, and a registry reading every declared block would
have no field it could rely on.

The testing registry has the shape already: `testing.suites` is keyed by
suite, each value is one object, the runner's fragment describes it
(`suite.schema.json` beside the runner), and the manifest schema mirrors the
composed fragments rather than knowing any runner's fields.

## Decision

The value under an ecosystem id is one object, described by that
ecosystem's own schema fragment, `lib/<id>/ecosystem.schema.json` beside its
module. The manifest schema guarantees three things and no more: every key
is a registered id, every value is an object the id's fragment accepts, and
a key with no fragment is rejected. There is no shorthand form; `{}` is a
complete declaration, meaning the ecosystem is present at its conventional
place. Presence is the declaration, so a block carries no enabling flag.

One field is common to every fragment: `path`, the ecosystem's own manifest
file relative to the repository root, `Cargo.toml`, `package.json`,
`pyproject.toml`, defaulting to that file's conventional name at the root.
Every ecosystem has such a file and every release role reads it, so its name
and meaning are fixed here, not by each fragment in its own words. Every
other field, `workspace` for cargo, is the fragment's alone: it means what
that ecosystem says it means, and no role outside that module reads it.

A block never carries a version. The version is the release's, and the
ecosystem's files follow it.

## Consequences

- `lib/cargo/ecosystem.schema.json` is the first fragment; node and python
  each gain one with `path` declared the same way and their own fields
  beside it.
- The `ecosystems` block in `schema/manifest.schema.json` is a mirror of the
  fragments, one `$ref` per id, kept by hand the way `testing.suites` is
  until the registry (OPS-613) composes it.
- The registry passes a block, with the fragment's defaults overlaid, to
  every role of its adaptor; a role that needs the manifest file finds it
  under `path` whichever ecosystem it belongs to.
- A CI surface reading the declaration before checkout (ADR 000006) can
  rely on the keys alone, since a block may be empty.
