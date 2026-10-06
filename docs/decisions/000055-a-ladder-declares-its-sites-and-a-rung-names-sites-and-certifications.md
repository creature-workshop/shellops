# ADR.55: A ladder declares its sites, and a rung names the sites a tag is put at and the certifications a candidate must earn

- Status: approved
- Date: 2026-10-05
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/640
- Argued from: https://linear.app/grand-cluster-city/issue/OPS-1580
- Implementation: OPS-1580, DOCS-4

## Context

[ADR.20@shellops](000020-a-branch-names-a-rung-and-only-moves.md) gives
each rung the branches it moves on each forge. The target kind
(`lib/targets`) carried that as forge-branch and Homebrew-tap targets, with
the forges site plugin standing for the forges a rung reaches. With a site
being where a version is put ([ADR.51@shellops](000051-a-site-is-where-a-deployment-puts-a-version.md)), a target is a
site, and the ladder was saying the same thing through two kinds.

Which repositories a tag is put in is shellops' own arrangement: six copies
of itself across three forge sets. Another project's ladder puts versions
at regions, at datacenters or on one branch, and has no list of
repositories at all.

## Decision

A ladder (`lib/promotion`) declares `@sites`, each as the site kind reads
it; a branch site carries its repository as the repository kind reads it
([ADR.54@shellops](000054-working-in-a-git-repository-is-the-repository-kind.md)). `@targets <rung>` names the sites a tag at the
rung is put at, in order. `@certifies <rung>` names the certifications a
candidate for the rung must earn ([ADR.52@shellops](000052-a-certification-is-what-a-candidate-earns-and-a-projects-certifications-are-its-own.md)); a ladder that
leaves it out needs none. The target kind goes.

The promotion kind has no notion of a repository. It carries a site as the
ladder wrote it and reads nothing into it. The ladder says where a version
goes and what a candidate must earn; how a certification checks is the
certification's own.

shellops' list of its copies is shellops' own, in its own scripts, and its
ladder's sites and its certifications both read it.

## Consequences

- shellops' ladder names nine branch sites across its copies, and `alpha`,
  `beta` and `rc` each name the certification of that name.
- There is no default ladder. A project that declares none climbs none: a
  release puts its tag nowhere and proves no candidate, and says so.
- `lib/releases/reach.sh` puts `{tag, commit}` at each site a rung names;
  `lib/releases/candidate.sh` asks each certification a rung names.
- A site of another shape, a datacenter with its approvers, is carried as
  written.
