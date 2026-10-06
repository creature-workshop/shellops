# ADR.53: A pipeline is what a forge runs on a commit, not a certification, and the pipelines module is its own

- Status: approved
- Date: 2026-10-05
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/640
- Argued from: https://linear.app/grand-cluster-city/issue/OPS-1580
- Implementation: OPS-1580, DOCS-4

## Context

shellops' certification at a rung is that every forge it promotes across
ran the candidate green
([ADR.23@shellops](000023-a-forge-shows-no-sha-it-has-not-run.md)).
Written as a `runs` plugin of the certification kind
([ADR.52@shellops](000052-a-certification-is-what-a-candidate-earns-and-a-projects-certifications-are-its-own.md)), under `lib/certification`, that makes a
pipeline run a kind of certification and the forge the thing that proves.

A merge request's pipeline runs with no certification in sight. Running
something is an implementation detail of one kind of certification, and a
pipeline is a concept of its own.

## Decision

Pipelines are a module of their own, `lib/pipelines`, under neither the
certification kind nor the site kind. `pipelines__verdicts <repositories>
<sha>` puts the commit at the candidate branch of each hosted repository,
as a branch site ([ADR.51@shellops](000051-a-site-is-where-a-deployment-puts-a-version.md)), then waits for the pipeline
each repository's forge ran on it and reports the verdicts,
`{repository, forge, state, url}`. The repository this run is on is
neither pushed to nor waited for: its pipeline is this run. A mirrored
repository runs what arrives and is waited for. A repository on no forge
has no pipeline, and is left alone.

shellops' certifications compose this module. The module is not a kind.
There is one way a forge runs a commit, and it is not a certification.

## Consequences

- `.scripts/{alpha,beta,rc}.certification.op.sh` name their repositories
  and hand them to the pipelines module through one shared helper. The
  verdicts come back named for the repository.
- No `runs` certification exists, and the site kind has no staging role.
- `action forge report-run` records each verdict on the commit at the forge
  this clone came from.
