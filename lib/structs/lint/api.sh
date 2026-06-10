#!/bin/sh

: <<'DOC'
Enforcement for the structs API: rejects raw structured-data backend commands
(`jq`, `opx`) used outside the sanctioned `@`-sigil verb surface. Lives under
the structs module because it polices that module's boundary -- the structs
module (lib/structs/**) and `*.jq` script files are the only place the backend
is allowed to surface directly; @jq is the runtime escape hatch.
DOC

# Absolute path to this module's directory so the awk detectors resolve
# regardless of the caller's cwd.
__structs_lint__DIR="$SHELLOPS_DIR/lib/structs/lint"

# The structs module and *.jq scripts are the sanctioned backend surface.
__structs_lint__is_surface() {
  case "$1" in
    *.jq) return 0 ;;
    */lib/structs/*|lib/structs/*) return 0 ;;
  esac
  return 1
}

# Prints "<file>:<lineno>:<line>" for each raw jq/opx command-position call in
# the file not covered by a nearby '# structs-lint: allow' marker.
__structs_lint__scan_file() {
  awk -f "$__structs_lint__DIR/raw_backend.awk" -f "$__structs_lint__DIR/scan_file.awk" "$1"
}

# Prints offending added lines for raw jq/opx introduced in the staged diff of
# <file> (empty when there are none).
__structs_lint__scan_staged() {
  git -C "$PROJ" diff --cached -U0 -- "$1" \
    | awk -f "$__structs_lint__DIR/raw_backend.awk" -f "$__structs_lint__DIR/scan_diff.awk"
}

# Shared rejection guidance for the two public linters; <headline> is the
# one-line summary, followed by the standard remediation hints.
__structs_lint__reject() {
  error "$1"
  hint "Use the @-sigil verbs (@get, @set, @map, ...) or @jq for arbitrary filters."
  hint "If a call genuinely cannot be expressed via the API, mark it with"
  hint "'# structs-lint: allow' and explain why."
}

: <<'DOC'
  Rejects raw structured-data backend commands (`jq`, `opx`) used outside the
  sanctioned structs API. The structs module (lib/structs/**) and `*.jq` script
  files are the only place the backend is allowed to surface directly; @jq is
  the runtime escape hatch for arbitrary filters.

  A genuine raw-backend call that the verb surface cannot express may be kept by
  marking it with a `# structs-lint: allow` comment on, or within three lines
  above, the offending line (and explaining why, per house style).

  Usage: structs_lint_no_raw_jq <files...>

  Returns 0 if no unsanctioned calls are found, 1 otherwise (offenders printed
  to stderr).
DOC
structs_lint_no_raw_jq() {
  __structs_lint_no_raw_jq__violations=0

  for __structs_lint_no_raw_jq__file in "$@"; do
    [ -f "$__structs_lint_no_raw_jq__file" ] || continue
    __structs_lint__is_surface "$__structs_lint_no_raw_jq__file" && continue

    __structs_lint_no_raw_jq__hits="$(__structs_lint__scan_file "$__structs_lint_no_raw_jq__file")"
    if [ -n "$__structs_lint_no_raw_jq__hits" ]; then
      log "$__structs_lint_no_raw_jq__hits"
      __structs_lint_no_raw_jq__violations=1
    fi
  done

  if [ "$__structs_lint_no_raw_jq__violations" -ne 0 ]; then
    __structs_lint__reject "Raw jq/opx is not allowed outside the structs API."
    return 1
  fi

  return 0
}

: <<'DOC'
  Like structs_lint_no_raw_jq, but only flags raw jq/opx introduced on lines newly added
  in the staged diff -- the pre-commit mode that polices new code without
  blocking on the pre-existing backlog. An added line carrying a
  `# structs-lint: allow` marker is exempt.

  Usage: structs_lint_no_raw_jq_staged <files...>

  Returns 0 if no newly added unsanctioned calls are found, 1 otherwise.
DOC
structs_lint_no_raw_jq_staged() {
  __structs_lint_no_raw_jq_staged__violations=0

  for __structs_lint_no_raw_jq_staged__file in "$@"; do
    __structs_lint__is_surface "$__structs_lint_no_raw_jq_staged__file" && continue

    __structs_lint_no_raw_jq_staged__hits="$(__structs_lint__scan_staged "$__structs_lint_no_raw_jq_staged__file")"
    if [ -n "$__structs_lint_no_raw_jq_staged__hits" ]; then
      log "$__structs_lint_no_raw_jq_staged__file:"
      log "$__structs_lint_no_raw_jq_staged__hits"
      __structs_lint_no_raw_jq_staged__violations=1
    fi
  done

  if [ "$__structs_lint_no_raw_jq_staged__violations" -ne 0 ]; then
    __structs_lint__reject "New raw jq/opx is not allowed outside the structs API."
    return 1
  fi

  return 0
}
