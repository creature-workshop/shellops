#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/opx/seed.sh"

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
drawn at random from PROJ's seed, the one `ops compile` keeps in the bundle,
and the document's unit. The same document under the same unit prints the
same bytes on every compile and every machine, and two units draw different
ids. Where PROJ carries no seed yet the ids are drawn afresh. Fails when
stdin is not one JSON value.

    opx__from_json value trace/map < map.json  ->  xK_mQ 0.value
                                                   Lp3qR 1.commit:null.null

args:
  $1  The root node's role (optional, "value" when not given or empty)
  $2  The unit: the document's name within the compilation (optional)
  $3  The seed, in place of PROJ's (optional)
DOC
opx__from_json() {
  @awk "$__opx__DIR/emit.awk" \
    -f "$__opx__DIR/mapping.awk" \
    -f "$__opx__DIR/write_tree.awk" \
    -f "$__opx__DIR/from_json.awk" \
    -v root="${1:-}" \
    -v unit="${2:-}" \
    -v seed="${3:-$(__opx__seed)}"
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
    -f "$__opx__DIR/read_tree.awk" \
    -f "$__opx__DIR/to_json.awk"
}

: <<'DOC'
Prints the seed a document's ids are drawn from when the caller names none:
PROJ's, or a fresh one where PROJ carries none.
DOC
__opx__seed() {
  __opx__seed__owned="$(opx__seed__of_owner)"
  if [ -n "$__opx__seed__owned" ]; then
    printf '%s\n' "$__opx__seed__owned"
    return
  fi
  opx__seed__mint
}
