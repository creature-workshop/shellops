#!/bin/sh

: <<'DOC'
Enforcement for the structs API boundary: the backend's representation must not
leak into consumer code. The checks police that one boundary, so they share the
scanners, the exemptions, and the allow-marker escape hatch:

  * raw backend commands (`jq`, `opx`) used outside the `@`-sigil verb surface
  * bare empty `[]` / `{}` literals where `@obj` / `@arr` belong
  * a bare `true` / `false` printed by hand where `@true` / `@false` belong
  * an if/else that prints true and false, where `@succeeds` belongs

Lives under the structs module because it guards that module's boundary --
lib/structs/** and `*.jq` script files are the only place the backend is allowed
to surface directly; @jq is the runtime escape hatch.
DOC

import "$SHELLOPS_DIR/lib/git/api.sh"

# Absolute paths so the awk programs resolve regardless of the caller's cwd.
# Heredoc tracking comes from the shared lib/lint scanner runtime; booleans.awk
# is the library the boolean detectors share, loaded for every detector so one
# invocation shape serves them all.
__structs_lint__DIR="$SHELLOPS_DIR/lib/structs/lint"
__structs_lint__RUNTIME="$SHELLOPS_DIR/lib/lint/scan.awk"

# The structs module and *.jq scripts are the sanctioned backend surface.
__structs_lint__is_surface() {
  case "$1" in
    *.jq) return 0 ;;
    */lib/structs/*|lib/structs/*) return 0 ;;
  esac
  return 1
}

: <<'DOC'
The interpreter and op builtins predate the structs API and never import it:
their `{}` and `true` are values handed straight to raw jq, so routing them
through the constructors would bolt a structs dependency onto the interpreter
runtime. OPS-236 replaces that layer wholesale; until then its literals belong
to the backend, not to consumer code. Their raw jq/opx calls stay reported --
that is the OPS-236 backlog, and hiding it here would erase the only record of
it.
DOC
__structs_lint__is_raw_backend_layer() {
  case "$1" in
    */interpreter/*|interpreter/*) return 0 ;;
    */builtins/*|builtins/*) return 0 ;;
  esac
  return 1
}

# True when <file> is out of scope for the check driven by <detector>.
__structs_lint__is_exempt() {
  __structs_lint__is_surface "$2" && return 0
  [ "$1" = raw_backend.awk ] && return 1
  __structs_lint__is_raw_backend_layer "$2"
}

: <<'DOC'
Prints "<file>:<lineno>:<line>" for each line of <file> that <detector> rejects
and no '# structs-lint: allow' marker covers.
DOC
__structs_lint__scan_file() {
  [ -f "$2" ] || return 0

  awk \
    -v fname="$2" \
    -f "$__structs_lint__RUNTIME" \
    -f "$__structs_lint__DIR/booleans.awk" \
    -f "$__structs_lint__DIR/$1" \
    -f "$__structs_lint__DIR/boundary_scan.awk" \
    "$2"
}

: <<'DOC'
Same as __structs_lint__scan_file, but reports only lines added in <file>'s
staged diff.

It scans the whole staged blob and filters by added line number rather than
scanning the diff text, because a diff shows too little context to tell whether
a hunk sits inside a heredoc -- and prose mentioning "{}" is not a violation.
DOC
__structs_lint__scan_staged() {
  __structs_lint__scan_staged__added="$(git_staged_added_lines "$2" | tr '\n' ',')"
  [ -n "$__structs_lint__scan_staged__added" ] || return 0

  __structs_lint__scan_staged__indexed="$(git_index_path "$2")"
  git -C "$PROJ" show ":$__structs_lint__scan_staged__indexed" \
    | awk \
      -v fname="$2" \
      -v added="$__structs_lint__scan_staged__added" \
      -f "$__structs_lint__RUNTIME" \
      -f "$__structs_lint__DIR/booleans.awk" \
      -f "$__structs_lint__DIR/$1" \
      -f "$__structs_lint__DIR/boundary_scan.awk" \
      -
}

: <<'DOC'
  Runs <detector> over <files...> via <scanner>, printing every offender it
  finds. Both scanners detect the same way -- one detector, one awk run, the
  same heredoc and allow-marker handling -- and differ only in which lines they
  will report: __structs_lint__scan_file any line, __structs_lint__scan_staged
  only the lines the staged diff added.

  Usage: __structs_lint__audit <scanner> <detector> <files...>

  Returns 0 when every file is clean, 1 otherwise.
DOC
__structs_lint__audit() {
  __structs_lint__audit__scanner="$1"
  __structs_lint__audit__detector="$2"
  shift 2
  __structs_lint__audit__violations=0

  for __structs_lint__audit__file in "$@"; do
    __structs_lint__is_exempt \
      "$__structs_lint__audit__detector" "$__structs_lint__audit__file" && continue

    __structs_lint__audit__hits="$(
      "$__structs_lint__audit__scanner" \
        "$__structs_lint__audit__detector" "$__structs_lint__audit__file"
    )"

    [ -n "$__structs_lint__audit__hits" ] || continue
    log "$__structs_lint__audit__hits"
    __structs_lint__audit__violations=1
  done

  return "$__structs_lint__audit__violations"
}

# Reports <headline> as an error, then each remaining argument as a hint line.
__structs_lint__reject() {
  error "$1"
  shift

  for __structs_lint__reject__hint in "$@"; do
    hint "$__structs_lint__reject__hint"
  done
}

__structs_lint__reject_raw_jq() {
  __structs_lint__reject "$1" \
    "Use the @-sigil verbs (@get, @set, @map, ...) or @jq for arbitrary filters." \
    "If a call genuinely cannot be expressed via the API, mark it with" \
    "'# structs-lint: allow' and explain why."
}

__structs_lint__reject_empty_literal() {
  __structs_lint__reject "$1" \
    "Build them with the constructors: @arr for an array, @obj for an object." \
    "Writing one out spells the backend's representation, so it only stays correct" \
    "for as long as jq stays the backend; the constructors survive swapping it." \
    "If a literal genuinely cannot be replaced, mark it with" \
    "'# structs-lint: allow' and explain why."
}

__structs_lint__reject_boolean_literal() {
  __structs_lint__reject "$1" \
    "Spell the answer with the constructors: @true or @false." \
    "When the answer is whether a command succeeds, @succeeds <command> prints it." \
    "Writing true out spells the backend's representation of a boolean; the" \
    "constructors survive swapping it." \
    "If a printed true or false genuinely is not a struct boolean, mark it with" \
    "'# structs-lint: allow' and explain why."
}

__structs_lint__reject_boolean_branch() {
  __structs_lint__reject "$1" \
    "Replace the if/else with @succeeds <condition>: it runs the condition and" \
    "prints true or false for its exit status." \
    "A branch that must still print a literal answer uses @true or @false." \
    "If the shape genuinely cannot be replaced, mark it with" \
    "'# structs-lint: allow' and explain why."
}

: <<'DOC'
Prints the scanner <opts> selects: the staged-blob scanner under
`.added_only`, which reports only lines the staged diff added, and the
whole-file scanner otherwise.
DOC
__structs_lint__scanner_for() {
  if @is_true "$(@option "$1" added_only false)"; then
    printf '__structs_lint__scan_staged\n'
  else
    printf '__structs_lint__scan_file\n'
  fi
}

: <<'DOC'
Prints the verdict headline for <opts>: <added> under `.added_only`, so it
names the new lines it judged, and <whole> otherwise.

Usage: __structs_lint__headline <opts> <whole> <added>
DOC
__structs_lint__headline() {
  if @is_true "$(@option "$1" added_only false)"; then
    printf '%s\n' "$3"
  else
    printf '%s\n' "$2"
  fi
}

: <<'DOC'
  Rejects raw structured-data backend commands (`jq`, `opx`) used outside the
  sanctioned structs API. The structs module (lib/structs/**) and `*.jq` script
  files are the only place the backend is allowed to surface directly; @jq is
  the runtime escape hatch for arbitrary filters.

  Under <opts>.added_only only calls on lines newly added in the staged diff
  are flagged -- the pre-commit mode that polices new code without blocking on
  the pre-existing backlog.

  A genuine raw-backend call that the verb surface cannot express may be kept by
  marking it with a `# structs-lint: allow` comment on, or within three lines
  above, the offending line (and explaining why, per house style).

  Usage: structs_lint_no_raw_jq <opts> <files...>

  Returns 0 if no unsanctioned calls are found, 1 otherwise (offenders printed
  to stderr).
DOC
structs_lint_no_raw_jq() {
  __structs_lint_no_raw_jq__opts="$1"
  __structs_lint_no_raw_jq__scanner="$(__structs_lint__scanner_for "$1")"
  shift

  __structs_lint__audit "$__structs_lint_no_raw_jq__scanner" raw_backend.awk "$@" && return 0

  __structs_lint_no_raw_jq__headline="$(__structs_lint__headline \
    "$__structs_lint_no_raw_jq__opts" \
    "Raw jq/opx is not allowed outside the structs API." \
    "New raw jq/opx is not allowed outside the structs API."
  )"
  __structs_lint__reject_raw_jq "$__structs_lint_no_raw_jq__headline"
  return 1
}

: <<'DOC'
  Rejects bare empty array and object literals in consumer code, where `@arr`
  and `@obj` are the house idiom. A literal spells out how the current backend
  renders an empty struct, which hard-codes jq into every caller; the
  constructors keep that detail behind the API.

  Exempt: the structs module and `*.jq` scripts (there the literal *is* the
  backend representation), and the pre-API interpreter/builtins layer slated
  for replacement under OPS-236. Under <opts>.added_only only literals on lines
  newly added in the staged diff are flagged -- the pre-commit mode.

  A literal the constructors cannot express may be kept by marking it with a
  `# structs-lint: allow` comment on, or within three lines above, the offending
  line (and explaining why, per house style).

  Usage: structs_lint_no_empty_literals <opts> <files...>

  Returns 0 if no bare empty literals are found, 1 otherwise (offenders printed
  to stderr).
DOC
structs_lint_no_empty_literals() {
  __structs_lint_no_empty_literals__opts="$1"
  __structs_lint_no_empty_literals__scanner="$(__structs_lint__scanner_for "$1")"
  shift

  __structs_lint__audit "$__structs_lint_no_empty_literals__scanner" empty_literal.awk "$@" && return 0

  __structs_lint_no_empty_literals__headline="$(__structs_lint__headline \
    "$__structs_lint_no_empty_literals__opts" \
    "Bare empty array and object literals are not allowed outside the structs API." \
    "New bare empty array and object literals are not allowed outside the structs API."
  )"
  __structs_lint__reject_empty_literal "$__structs_lint_no_empty_literals__headline"
  return 1
}

: <<'DOC'
  Rejects a bare `true` or `false` printed by hand in consumer code -- `printf
  'true\n'`, `echo false`, `printf '%s\n' true` -- where `@true` and `@false`
  are the house idiom, and `@succeeds <command>` when the answer is a command's
  exit status. A printed literal spells the backend's boolean; the constructors
  keep that detail behind the API. A literal opening an if or else branch body
  is left to structs_lint_no_boolean_branches, which reports the predicate once.

  Exempt: the structs module and `*.jq` scripts, and the pre-API
  interpreter/builtins layer slated for replacement under OPS-236. Under
  <opts>.added_only only literals on newly added lines are flagged. A printed
  true or false that is not a struct boolean may be kept by marking it with a
  `# structs-lint: allow` comment on, or within three lines above, its line.

  Usage: structs_lint_no_boolean_literals <opts> <files...>

  Returns 0 if no hand-spelled booleans are found, 1 otherwise (offenders
  printed to stderr).
DOC
structs_lint_no_boolean_literals() {
  __structs_lint_no_boolean_literals__opts="$1"
  __structs_lint_no_boolean_literals__scanner="$(__structs_lint__scanner_for "$1")"
  shift

  __structs_lint__audit "$__structs_lint_no_boolean_literals__scanner" boolean_literal.awk "$@" && return 0

  __structs_lint_no_boolean_literals__headline="$(__structs_lint__headline \
    "$__structs_lint_no_boolean_literals__opts" \
    "Hand-spelled true and false are not allowed outside the structs API." \
    "New hand-spelled true and false are not allowed outside the structs API."
  )"
  __structs_lint__reject_boolean_literal "$__structs_lint_no_boolean_literals__headline"
  return 1
}

: <<'DOC'
  Rejects an `if` whose then or else branch begins by printing a bare `true`
  or `false`: a predicate spelled by hand, where `@succeeds <condition>` runs
  the condition and prints the boolean for its exit status. The finding is
  reported once per `if`, at the `if` line the rewrite replaces.

  Exempt: the structs module and `*.jq` scripts, and the pre-API
  interpreter/builtins layer slated for replacement under OPS-236. Under
  <opts>.added_only an `if` is flagged when its line or the printing line was
  newly added in the staged diff -- the pre-commit mode.

  A shape that cannot be replaced may be kept by marking it with a
  `# structs-lint: allow` comment on, or within three lines above, the `if`
  line (and explaining why, per house style).

  Usage: structs_lint_no_boolean_branches <opts> <files...>

  Returns 0 if no hand-spelled predicates are found, 1 otherwise (offenders
  printed to stderr).
DOC
structs_lint_no_boolean_branches() {
  __structs_lint_no_boolean_branches__opts="$1"
  __structs_lint_no_boolean_branches__scanner="$(__structs_lint__scanner_for "$1")"
  shift

  __structs_lint__audit "$__structs_lint_no_boolean_branches__scanner" boolean_branch.awk "$@" && return 0

  __structs_lint_no_boolean_branches__headline="$(__structs_lint__headline \
    "$__structs_lint_no_boolean_branches__opts" \
    "An if/else that prints true and false is a predicate spelled by hand." \
    "A new if/else that prints true and false is a predicate spelled by hand."
  )"
  __structs_lint__reject_boolean_branch "$__structs_lint_no_boolean_branches__headline"
  return 1
}
