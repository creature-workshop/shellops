# 000035 — An owner's OPX ids are drawn from a seed its bundle carries

2026-09-19

- Status: superseded by [ADR.47@shellops](000047-the-compiled-tree-is-derived-on-demand-and-never-tracked.md)

## Context

An OPX document names every node with an id, five characters of a
sixty-four-character alphabet, drawn at random so that no two nodes of a
compilation share one and a reference needs no path. Random ids drawn
afresh on every compile make a recompile rewrite every line of every
document: a diff of compiled output then shows nothing but ids, and a
reference held from one compile to the next points at nothing.

Two things have to hold at once. The ids stay random, so nothing about a
node's place in its document leaks into its name and a node that moves keeps
no claim on its old id's meaning. And the ids stay put, so the same document
compiled twice, on any machine, is the same bytes.

## Decision

Each owner has one seed, a number. `ops compile` mints it on the first
compile and writes it into the compiled tree as `opx.seed`; every compile
after carries the bundle's seed into the fresh tree before packing, so the
bundle, `.ops/@` (ADR 000038), tracks it with the rest of the compiled
output and the drift check never sees a seed it did not expect. This is the
default: a writer that names no seed draws from its owner's.

A document's ids are drawn from the owner's seed folded together with the
document's unit, its name within the compilation. One seed and one unit
always draw the same ids; two units of one seed draw different ones, which
is what keeps ids from repeating across a compilation that has a single
seed.

The draw is arithmetic the OPX writer carries itself, a Lehmer generator
whose products stay exact in awk's numbers, and not awk's `rand`, since no
two awks draw the same numbers from one seed. A seed therefore means the
same ids under every awk on every machine, the property ADR 000038 asks of
the bundle's own bytes.

Where an owner carries no seed, because it has not been compiled since
seeds were carried, a writer draws afresh rather than fail.

## Consequences

- The bundle no longer holds engine output alone: it holds that and the
  seed. An owner with no type plugin now carries a bundle, holding its seed
  and nothing else, where ADR 000038 had it carry none.
- A lost bundle is no longer rebuilt whole from `lib/`. The lowered plugins
  come back as they were; the seed is minted anew, and every id drawn from
  it changes. It is tracked, so `git checkout -- .ops/@` is the way back.
- An owner compiled before this decision fails the drift check, naming
  `opx.seed` as not compiled, until `ops compile` is run once. That is one
  commit per consumer, the first time it takes this version.
- `lib/opx/seed.sh` says where the seed stands and mints one; `lib/compile`
  carries it; `lib/opx/emit.awk` draws from it.
