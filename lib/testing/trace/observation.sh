#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
Reading a trace back as the facts a test leaves: which tracked files it
read and probed for, which programs it started, and which internet
addresses it reached for.

  testing__trace__facts   the facts of a trace, one per line
DOC

__testing__trace__DIR="$SHELLOPS_DIR/lib/testing/trace"

: <<'DOC'
Prints the facts a trace holds, one per line as "<kind>TAB<value>", sorted:
read and probe lines name tracked files, repository-relative; exec lines
name the programs started by basename; connect lines name the internet
addresses reached for. A file outside the repository or off the tracked
list is left out. With the scope children, the traced process's own facts
are left out too and only its descendants' count: the process is then a
harness that loaded itself before starting the command under study.

  testing__trace__facts trace.txt /repo /repo tracked.txt
  ->  exec	jq
      probe	lib/missing.sh
      read	lib/string/api.sh

args:
  $1  The trace file (from testing__trace__record)
  $2  The repository's absolute path
  $3  The absolute directory the traced command started in
  $4  A file listing the tracked files, one repository-relative path per line
  $5  The scope: all (the default) or children
DOC
testing__trace__facts() {
  awk \
    -v root="$2" \
    -v cwd="$3" \
    -v scope="${5:-all}" \
    -f "$__testing__trace__DIR/lines.awk" \
    -f "$__testing__trace__DIR/paths.awk" \
    -f "$__testing__trace__DIR/reads.awk" \
    "$4" \
    "$1" \
    | LC_ALL=C sort
}
