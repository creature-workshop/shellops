# ADR.52: A certification is what a candidate earns before its tag exists, and a project's certifications are its own

- Status: approved
- Date: 2026-10-05
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/640
- Argued from: https://linear.app/grand-cluster-city/issue/OPS-1580
- Implementation: OPS-1580, DOCS-4

## Context

A rung is earned before its tag is minted
([ADR.25@shellops](000025-a-rung-is-earned-before-its-tag.md)), and
shellops certifies off the trunk
([ADR.44@shellops](000044-certification-runs-off-the-trunk.md)). The
forges site plugin staged the candidate and proved it, so proving was
written as something a forge does to a candidate at a site. A forge runs
pipelines. It proves nothing. A test or a certification proves something.

Which forges run a shellops candidate at each rung is shellops' own
arrangement, not something every promotion does. A promotion in another
project certifies by whatever it certifies by: a test suite, a deployment
to a staging region, a person's approval.

## Decision

Proving a candidate is the `certification` kind (`lib/certification`), with
`@summary` and `@certify <sha>`. A certification is asked once with the
candidate, decides for itself what it checks and where, and prints its
verdicts, `{check, state, url}`, each check named in the certification's
own words. It is neither the site a version is put at nor the forge.

A ladder's rung names the certifications a candidate for it must earn
([ADR.55@shellops](000055-a-ladder-declares-its-sites-and-a-rung-names-sites-and-certifications.md)), and the release asks each in turn. Every
verdict must be green before the tag exists.

The standard library ships the kind and no certification. A project's
certifications are its own, under `.scripts` beside its ladder. shellops'
are `alpha`, `beta` and `rc`, named for its rungs. Each names the copies
of shellops, from shellops' own list, whose forges must run the candidate
green, and composes what the pipelines module reports
([ADR.53@shellops](000053-a-pipeline-is-not-a-certification.md)).

## Consequences

- `lib/releases/candidate.sh` asks the rung's certifications about the
  candidate and reads one list of verdicts. It knows nothing of
  repositories or forges.
- shellops' three certifications check what the forges site checked, so
  every ladder behaves as it did. A project that asks for more than green
  pipelines writes its own plugin and changes no library.
- `lib/git/forge.sh` says whether a repository is the one this run
  is on, so a certification can leave that one's pipeline to the run
  itself. It says nothing about proving.
