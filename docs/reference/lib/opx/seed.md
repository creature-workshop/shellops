# lib/opx/seed.sh (module)

The seed an owner's OPX ids are drawn from. `ops compile` mints it once and
carries it in the owner's bundle, .ops/@, with the rest of the compiled
output, so it is tracked: every compile after the first draws the same ids,
and a document written again keeps them. It speaks in paths and plain shell
alone, since the compile step loads it.

## Public functions

### `opx__seed__path`

Sets __opx__seed__path__file to where the seed stands in the compiled tree
<tree>. Sets a variable rather than printing, so the asking forks nothing.

  opx__seed__path .ops/__unp@cked__  ->  .ops/__unp@cked__/opx.seed

Usage: opx__seed__path <tree>

### `opx__seed__mint`

Prints a fresh seed: a number drawn from the system's randomness, or the
clock where there is none to draw from.

  opx__seed__mint  ->  2931084477

### `opx__seed__of_owner`

Prints the seed PROJ's compiled tree carries, or nothing when PROJ has not
been compiled since seeds were carried.

  opx__seed__of_owner  ->  2931084477

## Private functions


