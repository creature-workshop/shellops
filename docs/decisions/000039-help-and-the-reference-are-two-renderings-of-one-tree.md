# 000039 — Help and the reference are two renderings of one lowered tree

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

Which node a heredoc documents, and what that node is, is its label. The
lowering keys on the label and on nothing else about position.

| Label                 | Documents                                          |
| --------------------- | -------------------------------------------------- |
| `HELP`                | An entrypoint's usage text; marks the file as one  |
| `MODULE`              | A library file a consumer imports                  |
| `FRAGMENT`            | A library file only its own module imports         |
| `PUB_FUN` / `FUN`     | A function                                         |
| `PUB_VAR` / `VAR`     | A module-root variable                             |
| `PUB_CONST` / `CONST` | A module-root constant                             |

The `PUB_` prefix is the visibility entry of the node's `contract`, and a
check holds the name to it (ADR 000031). A module's page is its directory:
the `MODULE` doc opens it and each `FRAGMENT` doc is a section, and an
import of a `FRAGMENT` from outside its module is the private reach ADR
000031 already names.

Until the engine lowers library modules, a shell-side lowering beside
`kinds__lower` produces their tree and is the producer of record. The
engine takes over by shadow: its output is compared to the shell's over
the whole tree until the two agree, then the engine produces and the shell
lowering checks it, then the shell lowering is removed. At every step one
producer is of record and the other is a check, so there is one tree.

## Consequences

- The reference lands module by module and one leaf at a time: the `doc`
  leaf first, then `contract.args`, each its own merge request, so the
  first page renders before any declaration syntax exists.
- Each label is its own lint-n-sweep merge request, one stack (OPS-867
  and its children), and each ships the check that the name agrees with
  the label. `MODULE` and the function pair are enforced before the first
  lowering lands; the rest join the tree as their sweeps land.
- A fact help shows and the reference does not, or the reverse, is a
  renderer bug, and the fix is in the renderer, never in a doc block.
- A node with no `doc` leaf is a diagnostic from the lowering: for a
  public node it climbs from warning to error with its sweep, since the
  page renders broken without it; for a private node it stays a warning.
  There is no setting for either.
- `Usage:` and `args:` leave the doc blocks as the contract leaf takes
  them, the sweep ADR 000014 already names.
- The doc-block classifier under `lib/lint/comments/` and the lowering
  recognise a section by one rule, shared, so a heading the lint accepts
  is a heading the tree carries.
