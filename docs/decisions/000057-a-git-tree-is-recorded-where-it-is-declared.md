# ADR.57: A git tree is recorded where it is declared: a run-time import under dependencies.imports, and the git channel under dependencies.tools.git like every channel

- Status: approved
- Date: 2026-10-14
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/648
- Implementation: OPS-1616

## Context

[ADR.49@shellops](000049-ops-config-is-what-a-project-declares-and-ops-lock-is-what-the-resolver-derives.md)
says the lock pins tools per channel, and that the git channel of
`tools.yaml` holds the dev-time trees.
[ADR.50@shellops](000050-a-dependency-is-declared-by-feature-and-tier-and-resolves-to-the-newest-certified-commit.md)
says the resolver records the commit it chose for a dependency under
`dependencies`. The lock kept every git tree under one map of its own,
`dependencies.git`, with a scope on each entry, and left the git channel
out of `dependencies.tools`. So the git channel was the one channel the
lock did not record as a channel, and the boot and the resolver had a map
of their own to read.

## Decision

A git tree is recorded where it is declared. The run-time trees, declared
in `imports.yaml` and reached by walking them, are recorded under
`dependencies.imports`, one entry per repository: the commit, the
repository when the declaration named one, and the dependency it was
reached through and its mount when it was pinned as a submodule. The git
channel is recorded under `dependencies.tools.git` from the toolchain's
registry, shaped like every other channel's entries. The resolver walks
and records the imports alone; the git channel plugin fetches a dev-time
tree when the toolchain installs it. No entry carries a scope. The map it
is in says which it is.

The boot reads both maps without a JSON reader. It also reads
`dependencies.git` of a lock written before this, so a repository boots on
its old lock until its next `ops install` rewrites it.

## Consequences

- A lock written before this reads back as it is, and its first
  `ops install` converts it.
- The pins file names the git channel's trees before the imports, so a
  name in both resolves to the run-time tree.
- The resolver no longer fetches or checks the git channel. A repository
  pinned at one commit as an import and at another as a tool is two trees
  in the cache.
