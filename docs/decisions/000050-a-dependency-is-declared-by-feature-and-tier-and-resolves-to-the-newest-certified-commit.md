# ADR.50: A dependency is declared by the features it takes and the tier each needs, resolves to the newest commit certified for them, and loads at one commit per process

- Status: approved
- Date: 2026-09-30
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/607
- Argued from: https://linear.app/grand-cluster-city/issue/OPS-1459
- Implementation: OPS-1460, OPS-1465, STRATA-222, STRATA-223

## Context

[ADR.49@shellops](000049-ops-config-is-what-a-project-declares-and-ops-lock-is-what-the-resolver-derives.md)
gives a project a declaration and a record. A consumer takes a sibling
repository for some of its features and not others: shellops takes strata
for SILT and not for the archive; strata takes shell-logs. A shell library loads into one process, where
functions are one global table, so two copies of a run-time dependency
cannot coexist.
[ADR.21@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000021-a-repository-carries-boot-config-and-one-lock/adr.md)
gives the files; this record is the rule.

## Decision

- A `git` entry in `imports.yaml` names the repository, the features the
  project takes from it, and the tier each needs from the rungs of
  [ADR.25@shellops](000025-a-rung-is-earned-before-its-tag.md). A
  dev-time tree is an entry in `tools.yaml` instead. A submodule is
  declared the same way and recorded from its gitlink, not fetched.
- The file is the scope, in
  [ADR.33@strata](https://gitlab.creature-workshop.com/ksoft/strata/-/blob/main/adrs/000033-dependencies/adr.md)'s
  words, and the import graph checks it: a tree in `imports.yaml` must be
  reached from `lib/`, `cli/` or `actions/`, one in `tools.yaml` only from
  a test, a lint or CI. A mismatch refuses, naming the module. An ecosystem whose manifest declares scope is read through its
  adaptor ([ADR.8@shellops](000008-ecosystem-adaptors.md)); one that
  cannot keeps the declaration, unproven.
- The resolver reads the dependency's `.ops/lock` and takes the newest
  commit at which every feature named is certified at its tier or above,
  and whose version is at least the highest any path pins, Go's rule. It
  records that commit under `dependencies` in the consumer's lock, which
  is the pin. No such commit is a refusal naming the feature and the tier.
  A repository that certifies nothing yet is pinned by commit and taken as
  it stands.
- One commit of a run-time dependency per process. The resolver walks the
  `dependencies` of each run-time dependency's lock. Where two paths reach
  one repository, it takes the newest commit that satisfies every feature,
  tier and version asked along both. Two majors, or two commit pins on an
  uncertified repository, are refused naming both paths.
- A dev-time dependency is fetched for the repository that names it and
  not walked through. It composes its own commands from its own copy.
- Until a repository writes certificates, its pin is a commit and the
  resolver refuses a mismatch. OPS-1460 lands that form; the certified form follows once the pipeline writes the feature note.

```
strata:
  features: { silt: beta }     # take SILT at beta or above
  scope: run-time
```

## Consequences

- A bump is a re-resolution, not a hand-moved commit: the same merge
  request as a tool bump.
- A consumer takes a feature while the rest of the repository is in
  development. shellops needs no strata tag to take SILT, so STRATA-223
  asks how strata certifies features, not how it tags.
- A second major in one process stays refused; a lowering that mangles
  names by pinned SHA is the recorded escape (OPS-1464).
