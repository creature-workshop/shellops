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
drawn at random from the seed. The same document and seed always print the
same bytes, under any awk, so a caller that keeps its seed under version
control keeps its ids from one compilation to the next; opx__seed mints one.
With no seed the ids are drawn afresh. Fails when stdin is not one JSON
value.

    printf '{"a":[1,"x"]}' | opx__from_json value 20260919  ->  xK_mQ 0.value
                                                                Lp3qR 1.a
                                                                d1E02 2.item:int.1
                                                                nS01_ 2.item:string."x"

args:
  $1  The root node's role (optional, "value" when not given or empty)
  $2  The seed the ids are drawn from (optional, a fresh one when not given)
DOC
opx__from_json() {
  @awk "$__opx__DIR/emit.awk" \
    -f "$__opx__DIR/mapping.awk" \
    -f "$__opx__DIR/from_json.awk" \
    -v root="${1:-}" \
    -v seed="${2:-$(opx__seed)}"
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
Prints a fresh seed for a document's ids, drawn from the system's randomness,
or nothing where there is none to draw from. A caller that wants its ids to
last keeps the seed beside the document, under version control, and hands it
back on every write.

    opx__seed  ->  2931084477
DOC
opx__seed() {
  if [ ! -r /dev/urandom ]; then
    return 0
  fi
  od -An -N4 -tu4 /dev/urandom | tr -d ' '
}
