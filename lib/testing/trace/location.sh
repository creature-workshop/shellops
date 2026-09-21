#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Where the trace map lives: the directory a traced run writes it to and the
scorecard reads it from, the name that keeps a directory of maps in the
order they were recorded, and the schema every map is held to on both
sides.

  testing__trace__dir          the map directory
  testing__trace__read         the map at a path, held to the schema
  testing__trace__map_emit     write a map there, held to the schema
  testing__trace__map_files    the map files, oldest first
  testing__trace__latest_map   the newest map that reads
MODULE

__testing__trace__SCHEMA="$SHELLOPS_DIR/schema/testing-trace.schema.json"

: <<'CONST'
The name of the directory maps live in, by which a map is recognised
wherever a job's tree put that directory.
CONST
__testing__trace__DIR_NAME="testing-trace"

: <<'PUB_FUN'
The directory maps are written to and read from. Defaults under .ops, the
project-root home for what shellops generates; TESTING_TRACE_DIR points it
somewhere else, a CI cache path or a scratch directory holding a map
someone downloaded.

Usage: testing__trace__dir
PUB_FUN
testing__trace__dir() {
  printf '%s\n' "${TESTING_TRACE_DIR:-$PROJ/.ops/$__testing__trace__DIR_NAME}"
}

: <<'FUN'
Prints true when <map> satisfies the map schema, false when it does not.
The validator's own errors go to stderr either way.

args:
  $1  The map
FUN
__testing__trace__valid() {
  @succeeds @validate "$1" "$__testing__trace__SCHEMA"
}

: <<'PUB_FUN'
Prints the map at <path>, and returns non-zero without printing when the
file does not parse or the schema rejects it.

args:
  $1  The map file

Usage: testing__trace__read <path>
PUB_FUN
testing__trace__read() {
  @load "$1" "$__testing__trace__SCHEMA" 2>/dev/null
}

: <<'FUN'
The map file's name: when the run was recorded, then the commit it ran at
or the process id outside CI, so a directory sorts by recording and two
maps of one commit cannot collide.

    __testing__trace__filename 2026-09-18T20:00:00Z 9fa43442  ->  20260918T200000Z-9fa43442.json

args:
  $1  The recording timestamp
  $2  The commit, or empty outside CI
FUN
__testing__trace__filename() {
  __testing__trace__filename__stamp="$(printf '%s' "$1" | tr -d ':-')"
  __testing__trace__filename__id="${2:-$$}"
  printf '%s-%s.json\n' \
    "$__testing__trace__filename__stamp" \
    "$(printf '%s' "$__testing__trace__filename__id" | cut -c1-8)"
}

: <<'PUB_FUN'
The map files in the map directory, one path per line, oldest first. No
maps is no output.

Usage: testing__trace__map_files
PUB_FUN
testing__trace__map_files() {
  __testing__trace__map_files__dir="$(testing__trace__dir)"
  (
    cd "$__testing__trace__map_files__dir" 2>/dev/null || exit 0
    set +f
    for __testing__trace__map_files__f in *.json; do
      [ -f "$__testing__trace__map_files__f" ] \
        && printf '%s/%s\n' "$__testing__trace__map_files__dir" "$__testing__trace__map_files__f"
    done
  ) | sort
  # A directory holding no *.json is a clean empty result, not a failure: the
  # unmatched glob's [ -f ] test would otherwise leak rc=1 to a `set -e` caller.
  return 0
}

: <<'PUB_FUN'
Prints the newest map the directory holds that the schema accepts, or
nothing when it holds none. A map that does not read is skipped with a
warning rather than taken as the newest.

Usage: map="$(testing__trace__latest_map)"
PUB_FUN
testing__trace__latest_map() {
  __testing__trace__latest_map__files="$(testing__trace__map_files | sort -r)"
  @defined "$__testing__trace__latest_map__files" || return 0

  printf '%s\n' "$__testing__trace__latest_map__files" | {
    while IFS= read -r __testing__trace__latest_map__file; do
      @defined "$__testing__trace__latest_map__file" || continue
      if testing__trace__read "$__testing__trace__latest_map__file"; then
        exit 0
      fi
      warn "testing/trace: skipping unreadable map $__testing__trace__latest_map__file"
    done
    exit 0
  }
}

: <<'PUB_FUN'
Writes <map> to the map directory and prints the file it wrote. Refuses a
map the schema rejects, and fails when the directory cannot be written:
unlike a run's record, a map nobody can read is the whole result of the run
that made it.

args:
  $1  The map (from testing__trace__map)

Usage: testing__trace__map_emit "$map"
PUB_FUN
testing__trace__map_emit() {
  if ! @is_true "$(__testing__trace__valid "$1")"; then
    error "testing/trace: refusing to write a map the schema rejects (errors above)."
    return 1
  fi

  __testing__trace__map_emit__dir="$(testing__trace__dir)"
  mkdir -p "$__testing__trace__map_emit__dir" || return 1
  __testing__trace__map_emit__file="$__testing__trace__map_emit__dir/$(__testing__trace__filename \
    "$(@get "$1" '.recorded_at')" \
    "$(@get "$1" '.commit' '')"
  )"
  printf '%s\n' "$1" > "$__testing__trace__map_emit__file" || return 1
  log "testing/trace: wrote $__testing__trace__map_emit__file"
  printf '%s\n' "$__testing__trace__map_emit__file"
}
