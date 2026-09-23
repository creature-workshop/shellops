# ADR.44: shellops certifies off the trunk, and main moves once per landing

- Status: approved
- Date: 2026-09-22
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/538
- Implementation: OPS-1162, OPS-1163, OPS-1164

## Context

[ADR.34@shellops](000034-a-climb-is-one-run-amending-one-record-commit.md)
rewrites a record commit on main under a lease, so main moves twice per merge
and a landing ends the climb. Since 2026-09-19, main has reached dev.86 and
shellops has earned one alpha.

The global ADRs settle the concepts: tiers
([ADR.2@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000002-tiers-are-badges/adr.md)),
a trunk that moves once
([ADR.3@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000003-the-trunk-moves-once/adr.md)),
records off the trunk and `certified`
([ADR.4@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000004-records-off-the-trunk/adr.md)),
and tags that carry one counter per version
([ADR.17@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000017-one-counter-leads-the-tag/adr.md)).
They leave names, branches and schemas to each repository.

## Decision

shellops adopts all four.

This record supersedes
[ADR.34@shellops](000034-a-climb-is-one-run-amending-one-record-commit.md)
whole. Main moves only when an approved merge request lands. The merge
commit is tagged dev, and no job commits to main.

It keeps three things:

- **The stamp check** is ADR.34's provenance by tree: a record's parent is on
  main, and the record's tree differs from that parent's in the version files
  alone. It guards every advance of `certified` and every branch move.
- **`auto-promote-until`**
  ([ADR.33@shellops](000033-a-repository-names-the-highest-rung-promotion-reaches-on-its-own.md))
  names the last tier an attempt earns with no person. shellops names rc. A
  person grants stable by approving the merge request `ops promote` opens,
  and the bot writes the stable record. Nothing merges into main.
- **The sites and targets** in `.scripts/shellops.promotion.op.sh`.

It names:

- The **version files** are `manifest.json`, `engine/Cargo.toml` and
  `engine/Cargo.lock`, the set `releases__release_files` names. The stamp
  check and check B exempt this set alone, so a file joins it only by an ADR.
- On main, the **manifest** holds `latest` as the version and `dev`, with no
  counter. On a record, it holds the full name:

  ```
  main:       "latest": "0.67.0-dev"     tagged 0.67.0-1.dev, 0.67.0-2.dev, ...
  a record:   "latest": "0.67.0-6.rc"    tagged 0.67.0-6.rc
  stable:     "latest": "0.67.0"         tagged 0.67.0
              "stable": "0.67.0"
  ```

  `stable` is set on the stable record, before `certified` advances, and
  never on main. `releases` leaves the file, since nothing reads it.
- **Tags** are bare: `<version>-<counter>.<tier>` below stable, and the
  version alone at stable. shellops takes this form at 0.67.0, and the
  Homebrew tap receives stable alone. A dev tag sits on a merge commit on
  main. Every other tag sits on a record.
- **`certified`** is a branch on the box, mirrored to Forgejo. It is
  shellops' own record of what every site should show, and no consumer reads
  it. The staging and public sites keep their tier branches
  ([ADR.20@shellops](000020-a-branch-names-a-rung-and-only-moves.md)).
- **A record's tag** goes to origin in one atomic push with the record. The
  push for an attempt's top tier carries `certified` too. The tag reaches the
  other sites when promote moves its tier's branches. A dev tag never leaves
  the internal site.

## Consequences

- The scheduler drops its base on the record's parent, and the merging rule
  drops the release job's leased force-push.
- Main promises green on the suites each change touches, and `certified`
  promises the full suite.
- shellops renames rung, ladder and climb to tier, certification and
  attempt.
