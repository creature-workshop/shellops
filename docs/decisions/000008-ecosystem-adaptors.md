# 000008 — Ecosystems are a registry of adaptors behind one contract

Status: proposed · 2026-09-09

## Context

A release writes the version into every file that records it: `manifest.json`
always, and a Cargo.toml, a package.json or a pyproject.toml when the
repository has one. The manifest declares which (ADR 000006), and
`action release prepare` reads that declaration. Today it reads one key,
`ecosystems.cargo`, and calls lib/cargo by name, so a second ecosystem would
be a second `if` in the release action, and a CI template that named a
language would be back to the by-tool coupling the forge package just shed.

The testing adapter (ADR 000003) already answers this shape: adaptors
register under an id, a contract is validated when they register, each one
describes its own manifest block, and a verb runs once per selected id. Forge
and deployment are the same registry with a selection that yields one id.

## Decision

Ecosystems are a registry in `lib/ecosystems/`, shaped like the testing
adapter, and an ecosystem's release roles live in the ecosystem's own module.
The adaptor is a structural-contract plugin, `lib/<id>/<id>.release.op.sh`,
declaring `@release.<id>()`; the interpreter's release binder re-homes its
inner roles to the flat `<id>_release_<role>` functions the registry calls:

    <id>_release_schema            the JSON Schema fragment for the manifest's
                                   ecosystems.<id> block, composed into the
                                   manifest schema the way suites are
    <id>_release_defaults          the block's defaults, overlaid by the manifest
    <id>_release_version <config>  the version the ecosystem's files record now
    <id>_release_sync_version <config> <version>
                                   write the version into those files, refreshing
                                   any lockfile, provisioning its own toolchain
    <id>_release_version_files <config>
                                   the files the sync writes, so a release commit
                                   names exactly them

The registry knows ids and roles, never a module's insides; lib/cargo keeps
its writers and its plugin file calls them. A module that wants to take part
in releases gains one file, and the registry gains one import.

Selection follows ADR 000004: the manifest's `ecosystems` object is the
source, its keys are adaptor ids, its values their config. A verb over the
registry runs for every declared id; an id declared with no adaptor
registered fails on a clear message before anything is written. There is no
environment source: what a repository is written in does not change between
mirrors.

Every adaptor stays addressable by name (ADR 000005): `action cargo
sync-version` is the cargo adaptor's own entrypoint, and `action ecosystems
sync-version` is the registry's, dispatching to the same functions.
`release prepare` calls the registry and names no language.

The contract grows by role, not by ecosystem: when publishing joins the
release chain it is a `_publish` role every adaptor may implement, not a
second registry.

## Consequences

- The hand-written `cargo` block in `schema/manifest.schema.json` becomes the
  cargo adaptor's `_release_schema` fragment, and the composed `ecosystems` schema
  rejects an undeclared key the way an unknown runner is rejected.
- lib/cargo gains `cargo.release.op.sh`, whose `@sync_version` calls the
  module's existing writers; `action cargo sync-version` calls the re-homed
  role rather than the other way round. node and python gain the same file
  in their own modules when their turn comes.
- The interpreter gains `interpreter_load_release`, a binder beside the
  runner one, so the desugaring is the same mechanism with a different prefix.
- `release prepare`'s release files are `manifest.json` plus the union of
  every declared adaptor's `_release_version_files`; its recorded-tip check
  reads every adaptor's `_release_version`, so a crate that lags the manifest is still
  synced into the release commit.
- The forge CI template carries no language input, ever; a new ecosystem is
  a new plugin directory and a manifest declaration in the repositories that
  use it.
- OPS-613 is the implementation ticket; OPS-445 extends the same declaration
  to the lint and install registries.
