# ADR.69: A git tree is linked at the path its entry names, in imports.yaml and in the git channel of tools.yaml alike, and the lock calls that path link

- Status: approved
- Date: 2026-12-02
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/783
- Implementation: OPS-1922

## Context

[ADR.50@shellops](000050-a-dependency-is-declared-by-feature-and-tier-and-resolves-to-the-newest-certified-commit.md)
declares a run-time git dependency in `imports.yaml` and a dev-time one in
the git channel of `tools.yaml`.
[ADR.57@shellops](000057-a-git-tree-is-recorded-where-it-is-declared.md)
records each where it is declared. The boot fetches every tree into
`.ops/cache/<name>/<commit>` and exports `<NAME>_DIR`.

A tool that reads files only from a fixed place in the repository cannot
read a variable. Tectonic reads LaTeX packages only from `src/`, so a
repository that imported one also took it as a submodule, which pins the
commit twice, or linked the tree by hand in its build recipe.

The lock already recorded a path, under `mount`, for a tree that a
dependency pins as a submodule, and the boot made a symbolic link there.

## Decision

An entry for a git tree may name a `symlink`: a path inside the repository
that declares it. The key is the same in `imports.yaml` and in the git
channel of `tools.yaml`, so it stays the same if the two files become
one.

```yaml
# .ops/config/imports.yaml
workshop-style:
  commit: 61a6a4e5503ec4f6b5a9c5ba628f0458ed19dcf9
  symlink: src/workshop-style
```

```yaml
# .ops/config/tools.yaml
git:
  shell-goldens:
    version: 0bed61d8fa953740366e1418591d355e05f6e87a
    symlink: test/goldens
```

- The lock records the path under `symlink`, on the entry, in both maps.
  The path of a tree that a dependency pins as a submodule is recorded
  under `symlink` as well. A lock that has it under `mount` is read the same
  way, and the next `ops install` writes `symlink`.
- An entry with a link and no `via` is linked inside the repository. An
  entry with a link and a `via` is linked inside the tree of the
  dependency it was reached through, as before.
- A tree that shellops declares for a consumer is not linked in the
  consumer. Its link is a path inside shellops.
- The boot makes the link in the repository, by a relative path, after
  the structs library loads. It checks the link in every shell, so a link
  that was removed is made again.
- The boot refuses a link that is absolute or that has `..` in it. It
  also refuses to replace a file or a directory that is not a link, so a
  link never removes a person's files.
- The repository ignores the path in its `.gitignore`. The link is
  derived from the lock, like the cache.

ADR.50 and ADR.57 stand in everything else.

## Consequences

- A repository takes a tree that a tool reads from a fixed path with one
  entry, and the commit is written once.
- A shellops older than this record does not read `symlink`. When it walks
  the lock of a dependency written by a newer shellops, it does not link
  the trees that the dependency reaches through another.
