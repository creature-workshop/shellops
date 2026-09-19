#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
OPX as a data format: a JSON value stored as an OPX document and read back.

OPX writes a tree one node per line, "<id> <depth>.<role>" for a node with
children and "<id> <depth>.<role>:<type>.<value>" for a leaf, so a program
reads it a line at a time with no parser: grep finds a role, and an awk rule
reads a field. lines.awk beside this file is what an awk program loads to
read a line, emit.awk what it loads to write one, and mapping.awk says how a
JSON value is laid out. Both translators run on awk alone, whichever backend
structs is on.
DOC

__opx__DIR="$SHELLOPS_DIR/lib/opx"

: <<'DOC'
Prints the JSON document on stdin as an OPX document, every node under an id
drawn at random, so no two documents of one compilation share one. Fails
when stdin is not one JSON value.

    printf '{"a":[1,"x"]}' | opx__from_json  ->  xK_mQ 0.value
                                                 Lp3qR 1.a
                                                 d1E02 2.item:int.1
                                                 nS01_ 2.item:string."x"

args:
  $1  The root node's role (optional, "value" when not given)
DOC
opx__from_json() {
  @awk "$__opx__DIR/emit.awk" \
    -f "$__opx__DIR/mapping.awk" \
    -f "$__opx__DIR/from_json.awk" \
    -v root="${1:-}" \
    -v seed="$(__opx__seed)"
}

: <<'DOC'
Prints the OPX document on stdin as one compact line of JSON, the inverse of
opx__from_json. Fails, naming the line, on one that is no OPX node or that
is out of place in the tree.

    opx__to_json < value.opx  ->  {"a":[1,"x"]}
DOC
opx__to_json() {
  @awk "$__opx__DIR/lines.awk" \
    -f "$__opx__DIR/mapping.awk" \
    -f "$__opx__DIR/to_json.awk"
}

: <<'DOC'
Prints a number to seed a document's ids with, drawn from the system's
randomness, or nothing where there is none to draw from.
DOC
__opx__seed() {
  if [ ! -r /dev/urandom ]; then
    return 0
  fi
  od -An -N4 -tu4 /dev/urandom | tr -d ' '
}
