# 000034 — Help and the reference are two renderings of one lowered tree

2026-09-18

## Context

ADR 000009 makes the lowered tree the registry document, with no second
format. ADR 000012 puts a function's doc block on its role as a `doc` leaf
so help text comes from the tree. ADR 000014 declares what a role takes,
returns and raises on the kind, so a `Usage:` line is generated, never
written. None of them says where a public reference comes from, and
OPS-827 asks: shellops needs a page per module a stranger can read.

The short road is a second extractor, an awk over the doc blocks in
`lib/`, feeding a renderer of its own. Two extractors read the same heredoc
two ways, and the day one of them learns a section the other does not,
`--help` and the reference disagree about the same function, which a
reader cannot tell from the function having changed.

## Decision

The lowered tree is the one source both renderers read. Every function
node in it carries two leaves: `doc`, the prose of its heredoc, and
`contract`, the facts a caller relies on, each a named entry. The first
entry is `args`, filled from the doc block's `args:` section until a
declaration carries it; a role's contract is filled from its kind's
signature (ADR 000014). Help text and the reference are two renderers of
that tree. Neither reads source, and the compile step is the one
extractor.

Which leaf a heredoc fills is its label: `FILEDOC` is the module's `doc`,
`DOC` the function's (OPS-867). The lowering keys on the label and on
nothing else about position.

Until the engine lowers library modules, the lowering that produces their
tree is written on the shell side, the way `kinds_lower` is, and the engine
takes it over with the rest.

## Consequences

- The reference lands module by module and one leaf at a time: the `doc`
  leaf first, then `contract.args`, each its own merge request, so the
  first page renders before any declaration syntax exists.
- The `FILEDOC` split is the one prerequisite; it is enforced before the
  first lowering lands.
- A fact help shows and the reference does not, or the reverse, is a
  renderer bug, and the fix is in the renderer, never in a doc block.
- `Usage:` and `args:` leave the doc blocks as the contract leaf takes
  them, the sweep ADR 000014 already names.
- The doc-block classifier under `lib/lint/comments/` and the lowering
  recognise a section by one rule, shared, so a heading the lint accepts
  is a heading the tree carries.
