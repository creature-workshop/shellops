#!/bin/sh

import "$SHELL_LINT_DIR/shell/lint/api.sh"

: <<'FRAGMENT'
The digit-name check. A variable or a register whose own name contains a
digit is a counter, not a name for what the variable holds. The own name
is the last segment: a digit in the module or the function, such as
likec4 or h1, names that function. The detector is
lib/naming/digit_name.awk over the shared scanner runtime, so a heredoc
body is never a name. Single-quoted text is never a name either, because
the shell does not expand it.
FRAGMENT

# CONST: The directory of the detector, absolute so the caller's cwd does not matter.
__naming__check__DIR="$SHELLOPS_DIR/lib/naming"

# CONST: The scanner runtime the detector is loaded with; it tracks heredocs.
__naming__check__RUNTIME="$SHELL_SCAN_DIR/shell/scan/scan.awk"

: <<'FUN'
Prints every finding the detector reports in <files...>, as
"<file>:<lineno>: <why>", every file in one awk.
FUN
__naming__check__scan_files() {
  awk \
    -f "$__naming__check__RUNTIME" \
    -f "$__naming__check__DIR/digit_name.awk" \
    "$@"
}

: <<'FUN'
Runs the detector over <files...>, printing every offender rather than
stopping at the first.

Returns 0 when every file is clean, 1 otherwise.
FUN
__naming__check__audit() {
  __naming__check__audit__hits="$(lint__call_with_existing __naming__check__scan_files "$@")"
  @defined "$__naming__check__audit__hits" || return 0

  log "$__naming__check__audit__hits"
  return 1
}

: <<'PUB_FUN'
Rejects a variable or a register whose name contains a digit. A
positional parameter is only digits, so it is not a name.

Usage: naming__check__no_digit <opts> <files...>

<opts> is the run's options object; this check reads nothing from it.

A name that needs its digit keeps a `# digit-name-check: allow` on the
line, or within the three lines above it, saying why.

Returns 0 when every file is clean, 1 otherwise (offenders printed to
stderr).
PUB_FUN
naming__check__no_digit() {
  shift
  __naming__check__audit "$@"
}
