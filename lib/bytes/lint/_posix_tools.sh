#!/bin/sh

import "$SHELL_LINT_DIR/shell/lint/api.sh"

: <<'FRAGMENT'
The lint check that keeps a tree on lib/bytes, lib/digest and lib/random.
base64, sha256sum and uuidgen are not POSIX tools, and those three modules
do the same work in od, printf and awk. This directory holds the check and
nothing the three modules load at run time.

The detector is lib/bytes/lint/posix_tool.awk. It runs over the shared
scanner runtime, so it never reads a heredoc body as a call.
FRAGMENT

# CONST: The directory of the detector, absolute so the caller's cwd does not matter.
__bytes__lint__DIR="$SHELLOPS_DIR/lib/bytes/lint"

# CONST: The scanner runtime the detector is loaded with; it tracks heredocs.
__bytes__lint__RUNTIME="$SHELL_SCAN_DIR/shell/scan/scan.awk"

: <<'FUN'
Prints every finding the detector reports in <files...>, as
"<file>:<lineno>: <why>", every file in one awk.
FUN
__bytes__lint__scan_files() {
  awk \
    -f "$__bytes__lint__RUNTIME" \
    -f "$__bytes__lint__DIR/posix_tool.awk" \
    "$@"
}

: <<'FUN'
Runs the detector over <files...>, printing every offender rather than
stopping at the first.

Returns 0 when every file is clean, 1 otherwise.
FUN
__bytes__lint__audit() {
  __bytes__lint__audit__hits="$(lint__call_with_existing __bytes__lint__scan_files "$@")"
  @defined "$__bytes__lint__audit__hits" || return 0

  log "$__bytes__lint__audit__hits"
  return 1
}

: <<'PUB_FUN'
Rejects a call to base64, sha256sum or uuidgen, where bytes__base64,
digest__sha256 or random__uuid does the same work on POSIX tools alone.

Usage: bytes__lint__no_posix_stand_ins <opts> <files...>

<opts> is the run's options object; this check reads nothing from it.

A call the modules cannot replace keeps a `# posix-tools-check: allow` on
the line, or within the three lines above it. A sha256sum of a file of
many megabytes is one: awk hashes about 150 KB a second.

Returns 0 when every file is clean, 1 otherwise (offenders printed to
stderr).
PUB_FUN
bytes__lint__no_posix_stand_ins() {
  shift
  __bytes__lint__audit "$@"
}
