#!/usr/bin/env bash

: <<'DOC'
Enforcement for the structs API: rejects raw structured-data backend commands
(`jq`, `opx`) used outside the sanctioned `@`-sigil verb surface. Lives under
the structs module because it polices that module's boundary -- the structs
module (lib/structs/**) and `*.jq` script files are the only place the backend
is allowed to surface directly; @jq is the runtime escape hatch.
DOC

# Absolute path to this module's directory, captured at source time so the awk
# detectors resolve regardless of the caller's cwd.
__structs_lint__DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The structs module and *.jq scripts are the sanctioned backend surface.
function __structs_lint__is_surface() {
  local file="$1"
  [[ "$file" == *.jq ]] && return 0
  [[ "$file" == */lib/structs/* || "$file" == lib/structs/* ]] && return 0
  return 1
}

# Prints "<file>:<lineno>:<line>" for each raw jq/opx command-position call in
# the file not covered by a nearby '# structs-lint: allow' marker.
function __structs_lint__scan_file() {
  local file="$1"
  awk -f "$__structs_lint__DIR/raw_backend.awk" -f "$__structs_lint__DIR/scan_file.awk" "$file"
}

# Prints offending added lines for raw jq/opx introduced in the staged diff of
# <file> (empty when there are none).
function __structs_lint__scan_staged() {
  local file="$1"
  git -C "$PROJ" diff --cached -U0 -- "$file" \
    | awk -f "$__structs_lint__DIR/raw_backend.awk" -f "$__structs_lint__DIR/scan_diff.awk"
}

# Shared rejection guidance for the two public linters; <headline> is the
# one-line summary, followed by the standard remediation hints.
function __structs_lint__reject() {
  local headline="$1"
  error "$headline"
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
function structs_lint_no_raw_jq() {
  local files=("$@")
  local file violations=0

  for file in "${files[@]}"; do
    [[ -f "$file" ]] || continue
    __structs_lint__is_surface "$file" && continue

    local hits
    hits="$(__structs_lint__scan_file "$file")"
    if [[ -n "$hits" ]]; then
      log "$hits"
      violations=1
    fi
  done

  if [[ "$violations" -ne 0 ]]; then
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
function structs_lint_no_raw_jq_staged() {
  local files=("$@")
  local file violations=0

  for file in "${files[@]}"; do
    __structs_lint__is_surface "$file" && continue

    local hits
    hits="$(__structs_lint__scan_staged "$file")"
    if [[ -n "$hits" ]]; then
      log "$file:"
      log "$hits"
      violations=1
    fi
  done

  if [[ "$violations" -ne 0 ]]; then
    __structs_lint__reject "New raw jq/opx is not allowed outside the structs API."
    return 1
  fi

  return 0
}
