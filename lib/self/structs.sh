#!/bin/sh

: <<'MODULE'
What the boot settles for the structs library before it loads: the backend
its verbs run on, and under silt, SILT's verbs. The library reads
STRUCTS_BACKEND once, at its load, so the choice is made before .envrc
sources it and never again in the process.

  self__structs__backend                       ->  STRUCTS_BACKEND=silt, where SILT_DIR names the library
  STRUCTS_BACKEND=jq self__structs__backend    ->  STRUCTS_BACKEND=jq
MODULE

: <<'PUB_FUN'
Sets STRUCTS_BACKEND, when nothing set it, to the backend the structs
library runs on in this shell: silt when SILT_DIR names the SILT library,
which it does once the boot has fetched strata's tree; jq when it does not
and jq is installed; the awk engine otherwise, so ops install can run on a
machine that has nothing yet. A caller that set it, a test pinning a
backend, keeps its choice. Under silt, makes SILT's verbs present, since
the verbs run on them in the calling shell (ADR 000048). Sets a variable
rather than printing, so the boot forks nothing for it. Fails when silt is
the choice and SILT_DIR names no library.
PUB_FUN
self__structs__backend() {
  if [ -z "${STRUCTS_BACKEND:-}" ]; then  # structs-lint: allow -- plain shell, before structs loads
    __self__structs__backend__detect
  fi
  if [ "$STRUCTS_BACKEND" = silt ]; then
    self__structs__silt || return 1
  fi
}

: <<'FUN'
Sets STRUCTS_BACKEND to silt when SILT_DIR names the SILT library, to jq
when it does not and jq is installed, and to awk otherwise.
FUN
__self__structs__backend__detect() {
  if [ -f "${SILT_DIR:-}/api.sh" ]; then  # structs-lint: allow -- plain shell, before structs loads
    STRUCTS_BACKEND="silt"
  elif command -v jq >/dev/null 2>&1; then
    STRUCTS_BACKEND="jq"
  else
    STRUCTS_BACKEND="awk"
  fi
}

: <<'PUB_FUN'
Makes SILT's verbs present in this shell, sourcing the library from the
strata tree SILT_DIR names when they are not yet. Fails, saying so, when
SILT_DIR is unset or names no library.
PUB_FUN
self__structs__silt() {
  if command -v silt__from_yaml >/dev/null 2>&1; then
    return 0
  fi
  if [ -z "${SILT_DIR:-}" ] || [ ! -f "$SILT_DIR/api.sh" ]; then  # structs-lint: allow -- plain shell, before structs loads
    error "SILT_DIR does not name the SILT library; boot fetches strata before the shell loads (ADR 000048)"
    return 1
  fi
  . "$SILT_DIR/api.sh"
}
