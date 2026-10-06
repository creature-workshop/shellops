# ADR.51: A site is where a deployment puts a version, and nothing more

- Status: approved
- Date: 2026-10-05
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/640
- Argued from: https://linear.app/grand-cluster-city/issue/OPS-1580
- Implementation: OPS-1580, DOCS-4

## Context

The site kind (`lib/sites`) gave a promotion ladder's sites three roles:
stage a candidate, prove it, and reach the site with a tag's commit
([ADR.25@shellops](000025-a-rung-is-earned-before-its-tag.md)). The
forges plugin answered all three, so a site was a forge, and a forge was
where a candidate was proven.

The docs site ([DOCS-4](https://linear.app/grand-cluster-city/issue/DOCS-4))
needed a place where an ingest puts a version of a project's pages: a
branch of its repository, checked out, written to, committed and moved
under a lease. shell-docs wrote a second kind named `site` for it, with
roles to check out, put, stage and close. The kinds registry keeps one list
per kind name, so two kinds named `site` collide the moment one process
loads both, and the two contracts shared no role.

Kinds are traits: one thing implements several contracts through several
`op.sh` files. A kind is one concept, and a concept has one name.

## Decision

A `site` is where a deployment puts a version, and nothing more. Its roles
are `@summary` and `@put <name> <site> <version>`; the version is a struct
the plugin reads as it reads the site.

The site is the branch of a repository, not the forge the repository lives
on. `branch.site.op.sh` puts `{commit, tag, lease}` by moving the branch
to the commit: under a lease on a checkout's token for a docs ingest, or
under the provenance rule for a promotion. It lives beside the git library,
under `lib/git`, because git is what it is made of. A Homebrew tap is a
site too.

Proving a candidate is not a site's business
([ADR.52@shellops](000052-a-certification-is-what-a-candidate-earns-and-a-projects-certifications-are-its-own.md)), and neither is working in the repository a
branch belongs to ([ADR.54@shellops](000054-working-in-a-git-repository-is-the-repository-kind.md)).

## Consequences

- The forges site goes. `lib/releases/reach.sh` puts `{tag, commit}` at
  every site a rung names, the tap and the release's own move-branch put
  through the same role, and a ladder's sites carry their repositories
  ([ADR.55@shellops](000055-a-ladder-declares-its-sites-and-a-rung-names-sites-and-certifications.md)).
- shell-docs' own site kind goes; its `cli/ingest` puts through this one.
- A role's signature belongs on the kind
  ([ADR.14@shellops](000014-role-signatures-declared-on-the-kind.md)); the
  kinds this merge request adds declare theirs in their module
  documentation until the engine carries them.
