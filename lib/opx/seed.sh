#!/bin/sh

import "$SHELLOPS_DIR/lib/self/boot.sh"

: <<'MODULE'
The seed an owner's OPX ids are drawn from: the doc seed of the two its
boot, .ops/boot, carries as its corpus's identity (ADR.11@strata, ADR
000047), which this interim writer draws from alone until Strata reads the
header; the line seed rides the boot for it. Tracked, so a document written
again draws the same ids; `ops compile` copies it into the compiled tree,
and reads it back from there for an owner compiled before its boot carried
one. It speaks in paths and plain shell alone, since the compile step loads
it.
MODULE

# Where the seed stands in an owner's compiled tree.
__opx__seed__FILE='opx.seed'

: <<'PUB_FUN'
Sets __opx__seed__path__file to where the seed stands in the compiled tree
<tree>. Sets a variable rather than printing, so the asking forks nothing.

  opx__seed__path .ops/__unp@cked__  ->  .ops/__unp@cked__/opx.seed

Usage: opx__seed__path <tree>
PUB_FUN
opx__seed__path() {
  __opx__seed__path__file="$1/$__opx__seed__FILE"
}

: <<'PUB_FUN'
Prints a fresh seed: a number drawn from the system's randomness, or the
clock where there is none to draw from.

  opx__seed__mint  ->  2931084477
PUB_FUN
opx__seed__mint() {
  if [ -r /dev/urandom ]; then
    od -An -N4 -tu4 /dev/urandom | tr -d ' '
    return
  fi
  date +%s
}

: <<'PUB_FUN'
Prints PROJ's seed: the doc seed its boot carries, else the one its
compiled tree carries, or nothing when it has neither.

  opx__seed__of_owner  ->  2931084477
PUB_FUN
opx__seed__of_owner() {
  __opx__seed__of_owner__booted="$(self__boot__doc_seed "$PROJ")"
  if @defined "$__opx__seed__of_owner__booted"; then
    printf '%s\n' "$__opx__seed__of_owner__booted"
    return 0
  fi
  import__compiled_root "$PROJ"
  opx__seed__path "$__import__compiled_root__path"  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
  [ -f "$__opx__seed__path__file" ] || return 0
  IFS= read -r __opx__seed__of_owner__seed < "$__opx__seed__path__file" || true
  printf '%s\n' "$__opx__seed__of_owner__seed"
}
