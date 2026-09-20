# 000036 — A selector answers which tests a change selects, and dispatch unions the tiers under one rule for who may leave a test out

2026-09-18

## Context

Selection reads one model: the area map, declared in the testmap and
derived by the resolver, with the import scanners' closure over it. It is
the model being trusted and the only thing available to check it against,
and each new language a consumer brings costs a scanner. The trace
(`lib/testing/trace`, OPS-1000) is a second model, observed rather than
declared, and a judge may be a third; nothing in dispatch let a second
model in, let alone said which of them may be the reason a test is left
out.

## Decision

A selector is a plugin of kind selector, `<id>.selector.op.sh` defining
`@selector.<id>()` with two roles: `@select <changed> <context>`, printing
the tests it selects by suite, the changed files it claims to speak for and
the ones it cannot; and `@confidence`, one word of `testing__selectors__CONFIDENCE`.
The area map is `@selector.areas`, a prior.

Dispatch runs every registered selector and unions their tests. A changed
file is settled once a `ground_truth` selector claims it; a file only
`prior` selectors claim selects as it stands; a file no selector claims
widens the run, which is the mapping-drift rule read over every selector.
An `advisory` selector may add tests and is never the reason a file counts
as claimed. Only a `ground_truth` selector may be the reason a test is left
out.

The widening rules stay above selection and belong to no selector: a
forced run, a remapped testing config, no `area/*` label, an impacted area
tagged `full_suite`, an impacted area no test speaks for, and the net-new
rule for unclaimed files git reports as added.

The run's record names, per selector, its confidence, the files it claimed and
the tests it contributed, so an escape is attributable to a tier.

## Consequences

- A new source of selection is a plugin file under `lib/testing/selectors`,
  never a dispatcher change; `lib/testing/selectors/api.sh` loads every one
  under it at import.
- The trace selector (OPS-1004) lands as `ground_truth`, in shadow first;
  a judge (OPS-1005) as `advisory`.
- The rollup may read recall per selector off the record's attribution.
