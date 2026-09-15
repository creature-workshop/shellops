# 000032 — A construct ships the check that finds its hand-written shape

2026-09-15

## Context

Most of what the structs API offers replaces a spelling the tree already
had by hand: a printed `true` before `@true`, a printed digit before `@int`,
a `case` over bare words before `@enum`. Landing the construct alone leaves
both spellings live. New code picks whichever it read first, the old one
never goes away, and the sweep that would retire it is a ticket nobody
opens.

The checks under `lib/structs/lint/` show the other way. Each one landed
with the construct it holds the tree to (`boolean-literals` with `@true`,
`let-pairing` with `@let`, `enum-arms` with `@enum`), and the sweep was the
same merge request, so the check ran in full from its first pipeline.

## Decision

A merge request that introduces a construct with a hand-written equivalent
ships three things together: the construct, the check that finds the
hand-written shape, and the sweep of this tree that lets the check run in
full rather than under `added_only`.

The check is the definition of the shape, so it is written from the one
question a reviewer would otherwise ask by hand, and it names the construct
in its finding. A sweep too large for the merge request lands the check
under `added_only` with a lint-n-sweep ticket for the rest, the breeder's
loop from there.

A construct with no hand-written equivalent, a new verb over a backend, a
new adaptor, ships no check. The test is whether the shape is one a reader
would recognise and a program can find; a shape that needs judgement to
recognise is a review note, not a lint.

## Consequences

- The platform charter's unit of work names the check beside the construct,
  and a review of such a merge request asks for it when it is missing.
- Consumer repositories meet the check on their next shellops bump, which
  is the breeder's lane, not the feature's.
- `lint.json`'s `added_only` list is the record of unfinished sweeps; a
  name leaves it when its ticket closes.
