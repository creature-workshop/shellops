# ADR.45: A consumer's own shell modules live under scripts/, shell/ or src/, the lint's default library roots, and lint.json names others

- Status: approved
- Date: 2026-09-23
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/544
- Implementation: this merge request; the consumers move under OPS-1301

## Context

A consumer keeps what it says to shellops in a home of its choosing. Most
keep it under `scripts/` or `shell/`, beside the `ops` and `action`
dispatchers, the submodule at `shell/.ops`, the installer scripts and the
channel and tool plugins; one whose shell tooling is the product, as
strata-benchmark's dataset and roster are, keeps it under `src/`. A consumer
that defines a kind or a module of its own had nowhere ruled to put the
module.

The lint counts a file as a library only under a root-level `lib/` or
`interpreter/`, and
[ADR.31@shellops](000031-a-function-name-says-its-module-and-its-reach.md)
derives a name's module path from the directories under `lib/`. So
strata-benchmark landed `lib/dataset` and `lib/tool` at its root, where a
product's own library sits and where nothing says shellops is involved.

## Decision

- A consumer's own shell modules live under `scripts/`, `shell/` or `src/`,
  whichever home it keeps its shell in, laid out as shellops' own `lib/` is:
  `<home>/<module>/api.sh` is the module's barrel, and a fragment is its
  directory's own.
- An import spells the path from the project root:

  ```
  import "$PROJ/src/dataset/api.sh"
  ```

- A module's namespace is its path under its root, as under `lib/`:
  `src/dataset/api.sh` binds `dataset__` and `__dataset__`.
- The lint's library roots are `scripts/`, `shell/` and `src/` by default,
  `lib/` and `interpreter/` in shellops itself, and `library_roots` in
  `lint.json` names a repository's own list in their place. Every check
  that judges a file by where it sits, file, function and assignment
  labels, inline comments, public and private names, and private reach,
  reads the roots from one awk, `lib/lint/library_root.awk`.
- A kind a consumer defines names where its plugins sit, as shellops' kinds
  do.
- A root-level `lib/` in a consumer is its product's. The lint reads it
  only when `library_roots` names it.

Not taken: the root `lib/`, for the reason above; a `lib/` layer under the
home, which spelled nothing the home did not.

## Consequences

- strata-benchmark moves `lib/dataset` and `lib/tool` under `src/`, and its
  two entrypoints' imports with them, under its own ticket once its pin
  carries this record.
- The naming rule the agents repository carries names the three homes.
- The README's consumer layout names them.
- A shell file a consumer already keeps under one of the homes is a module
  from the release that carries this: a name or a doc that does not fit is a
  finding, held to new lines through `added_only` until its sweep lands.
