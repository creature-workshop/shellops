# ADR.54: Working in a git repository is the repository kind, and a repository knows the forge it lives on

- Status: approved
- Date: 2026-10-05
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/640
- Argued from: https://linear.app/grand-cluster-city/issue/OPS-1580
- Implementation: OPS-1580, DOCS-4

## Context

shell-docs' site kind had roles to check out, put, stage and close. Only
`put` is about where a version goes. Checking out, committing and removing
a worktree are about working in the repository the branch belongs to. A
checkout is not a kind of thing. It is something a repository does.

shellops' release code reached a repository through `lib/sites/forges.sh`,
which knew the host, namespace, token and candidate branch of each forge
and called that a site.

## Decision

Working in a git repository is the `repository` kind, in the git library
(`lib/git/repository.sh`):
`@summary`, `@checkout <ref> <dir>` printing a token, `@head <dir>`,
`@tip <ref>`, `@commit <dir> <message> <author> <email>`,
`@update <ref> <token> <commit>` under a lease, `@force <ref> <commit>`,
`@tag <tag>`, `@archive <dir> <out>`, `@remove <dir>` and `@prune`. The
role that moves a ref under a lease is named for `git update-ref`, because
`@push` is a structs verb. The kind, its first plugin `worktree` and the
branch site
([ADR.51@shellops](000051-a-site-is-where-a-deployment-puts-a-version.md))
all live in `lib/git`, because all three are made of git.

A repository knows the forge it lives on, when it lives on one
(`lib/git/forge.sh`): its adaptor, host, namespace, the variable its
token is in, its candidate branch, whether it is fed by mirror, and whether
it is the repository this run is on. A repository that names no forge lives
on none, as the docs site's does: git alone reaches it, nothing runs a
pipeline there, and nothing is asked of it. A program composes these; none
installs or configures anything.

## Consequences

- `lib/sites/forges.sh` goes. A branch site carries its repository, and
  shellops' list of its copies is shellops' own
  ([ADR.55@shellops](000055-a-ladder-declares-its-sites-and-a-rung-names-sites-and-certifications.md)).
- shell-docs' `cli/ingest` checks out, commits and archives through this
  kind, and puts through the site kind.
- A repository reached through a forge's API rather than a clone is a
  second plugin of this kind, and nothing that calls the kind changes.
