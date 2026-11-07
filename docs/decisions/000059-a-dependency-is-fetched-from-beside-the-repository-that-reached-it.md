# ADR.59: A dependency is fetched from beside the repository that reached it, so a lock names no host

- Status: approved
- Date: 2026-11-07
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/682
- Implementation: OPS-1733, OPS-1732

## Context

[ADR.57@shellops](000057-a-git-tree-is-recorded-where-it-is-declared.md)
records a run-time tree under `dependencies.imports` with the repository
it was declared as, and a direct declaration without one resolves beside
the consumer's origin. A tree reached through another repository took that
repository's declaration, which for the libraries was an absolute URL on
the box, so a copy of shellops on github.com still fetched strata's
dependencies from the box. The box is the development forge, and no
download target for a stranger. shellops is promoted across three forges
([ADR.25@shellops](000025-a-rung-is-earned-before-its-tag.md)), so a
copy of it on another forge has the same libraries beside it there.

## Decision

A dependency is fetched from beside the repository that reached it: beside
the consumer's own origin for a direct entry that names no repository, and
beside the parent's repository for one reached through another, whatever
the parent's declaration names: `../<name>.git` as git resolves it. The
lock records a dependency reached through another without a repository;
`<NAME>_URL` in the environment still names one by hand. A direct entry
may still name a repository of its own, which is taken as written.

Every dependency therefore has a copy beside every copy of its consumer,
on every forge the ladder reaches, kept current until it has a ladder of
its own.

## Consequences

- One lock serves every host: the box, the Forgejo mirror, the staging and
  public copies on github.com and gitlab.com.
- The libraries sit beside shellops on the box, under `ksoft/`, and their
  copies beside shellops' copies everywhere else, with a push mirror
  keeping each current.
- The `repository` a lock recorded for a tree reached through another is
  ignored when read and dropped on the next write.
- A copy whose siblings are not named as it is names them through
  `<NAME>_URL` itself. shellops' staging copy on GitHub, `shellops-staging`
  because GitHub has no groups inside an organisation, does so in its own
  workflow, from the names its lock records; the library knows nothing of
  it.
