#!/bin/sh

: <<'DOC'
Enforcement for the structs API boundary: the backend's representation must not
leak into consumer code. The checks police that one boundary, so they share the
scanners, the exemptions, and the allow-marker escape hatch:

  * raw backend commands (`jq`, `opx`) used outside the `@`-sigil verb surface
  * bare empty `[]` / `{}` literals where `@obj` / `@arr` belong
  * a bare `true` / `false` printed by hand where `@true` / `@false` belong,
    or `@succeeds` when an if/else exists only to print one
  * `-z` / `-n` asked of a value the API answered, where `@defined` belongs
  * `@let` / `@unlet` called inside `$(...)` or a pipe, where the bindings
    die with the subshell

Lives under the structs module because it guards that module's boundary --
lib/structs/** and `*.jq` script files are the only place the backend is allowed
to surface directly; @jq is the runtime escape hatch.
DOC

import \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/lint/api.sh"

# Absolute paths so the awk programs resolve regardless of the caller's cwd.
# Heredoc tracking comes from the shared lib/lint scanner runtime.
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
      -f "$__structs_lint__DIR/$1" \
      -f "$__structs_lint__DIR/boundary_scan.awk" \
      -
}

: <<'DOC'
  Runs <detector> over <files...> via <scanner>, printing every offender it
  finds. Both scanners detect the same way -- one detector, the same heredoc
  and allow-marker handling -- and differ in which lines they report and how
  many awks they run: __structs_lint__scan_file reports any line and runs
  once over every file, __structs_lint__scan_staged reports only the lines
  the staged diff added and reads one staged blob per awk.

  Usage: __structs_lint__audit <scanner> <detector> <files...>

  Returns 0 when every file is clean, 1 otherwise.
DOC
__structs_lint__audit() {
  __structs_lint__audit__scanner="$1"
  __structs_lint__audit__detector="$2"
  shift 2

  if [ "$__structs_lint__audit__scanner" = __structs_lint__scan_file ]; then
    __structs_lint__audit__hits="$(__structs_lint__scan_files_not_exempt "$@")"
  else
    __structs_lint__audit__hits="$(__structs_lint__scan_each_staged "$@")"
  fi
  [ -n "$__structs_lint__audit__hits" ] || return 0

  log "$__structs_lint__audit__hits"
  return 1
}

: <<'DOC'
Scans, in one awk, the files among <files...> that exist and that the
detector __structs_lint__audit named does not exempt.
DOC
__structs_lint__scan_files_not_exempt() {
  __structs_lint__scan_files_not_exempt__count=$#
  __structs_lint__scan_files_not_exempt__i=0
  while [ "$__structs_lint__scan_files_not_exempt__i" -lt "$__structs_lint__scan_files_not_exempt__count" ]; do
    if ! __structs_lint__is_exempt "$__structs_lint__audit__detector" "$1"; then
      set -- "$@" "$1"
    fi
    shift
    __structs_lint__scan_files_not_exempt__i=$((__structs_lint__scan_files_not_exempt__i + 1))
  done

  lint_call_with_existing __structs_lint__scan_files "$@"
}

: <<'DOC'
Prints "<file>:<lineno>:<line>" for each line of <files...> that the
detector __structs_lint__audit named rejects and no '# structs-lint: allow'
marker covers, every file in one awk.
DOC
__structs_lint__scan_files() {
  awk \
    -f "$__structs_lint__RUNTIME" \
    -f "$__structs_lint__DIR/$__structs_lint__audit__detector" \
    -f "$__structs_lint__DIR/boundary_scan.awk" \
    "$@"
}

: <<'DOC'
Prints the staged-diff findings of every file in <files...> the detector
does not exempt, one staged blob per awk.
DOC
__structs_lint__scan_each_staged() {
  for __structs_lint__scan_each_staged__file in "$@"; do
    __structs_lint__is_exempt \
      "$__structs_lint__audit__detector" "$__structs_lint__scan_each_staged__file" && continue
    __structs_lint__scan_staged \
      "$__structs_lint__audit__detector" "$__structs_lint__scan_each_staged__file"
  done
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
    "Spell a literal answer with the constructors: @true or @false." \
    "An if/else that exists to print one is @succeeds <condition>: it runs the" \
    "condition and prints true or false for its exit status." \
    "Writing true out spells the backend's representation of a boolean; the" \
    "constructors survive swapping it." \
    "If a printed true or false genuinely is not a struct boolean, mark it with" \
    "'# structs-lint: allow' and explain why."
}

__structs_lint__reject_string_test() {
  __structs_lint__reject "$1" \
    "Ask @defined \"\$value\" (or ! @defined) instead." \
    "@get answers the string null for a missing key, and -z / -n read null as" \
    "present; @defined is false for both null and the empty string." \
    "If the test genuinely wants the string's length, mark it with" \
    "'# structs-lint: allow' and explain why."
}

__structs_lint__reject_subshell_let() {
  __structs_lint__reject "$1" \
    "Call @let and @unlet as statements: they bind and release in the calling" \
    "shell, and a subshell keeps what they did to itself." \
    "Read the values you want back from one with @get, or bind first and use" \
    "the variables inside the substitution." \
    "If the subshell is the point, mark the line with '# structs-lint: allow'" \
    "and explain why."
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
  exit status. A literal opening an if or else branch body is reported once per
  `if`, at the `if` line the `@succeeds` rewrite replaces; that `if` line is
  the one <opts>.added_only and `# structs-lint: allow` read.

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
  Rejects a `-z` or `-n` test on a value the structs API answered, where
  `@defined` is the question: `@get` prints the string null for a missing key,
  and `-z` / `-n` read null as present. A value is the API's when the test
  wraps a `$(@verb ...)` substitution, or names a variable the same function
  last assigned from one; a later assignment from anything else releases it.

  Exempt: the structs module and `*.jq` scripts, and the pre-API
  interpreter/builtins layer slated for replacement under OPS-236. Under
  <opts>.added_only only tests on newly added lines are flagged. A test that
  genuinely wants the string's length may be kept by marking it with a
  `# structs-lint: allow` comment on, or within three lines above, its line.

  Usage: structs_lint_no_string_tests <opts> <files...>

  Returns 0 if no such tests are found, 1 otherwise (offenders printed to
  stderr).
DOC
structs_lint_no_string_tests() {
  __structs_lint_no_string_tests__opts="$1"
  __structs_lint_no_string_tests__scanner="$(__structs_lint__scanner_for "$1")"
  shift

  __structs_lint__audit "$__structs_lint_no_string_tests__scanner" defined_test.awk "$@" && return 0

  __structs_lint_no_string_tests__headline="$(__structs_lint__headline \
    "$__structs_lint_no_string_tests__opts" \
    "A structs value is tested with -z or -n, where @defined is the question." \
    "A new -z or -n test asks a structs value, where @defined is the question."
  )"
  __structs_lint__reject_string_test "$__structs_lint_no_string_tests__headline"
  return 1
}

: <<'DOC'
  Rejects `@let` or `@unlet` called inside a command substitution or on the
  right of a pipe: both run in a subshell, so the bindings never reach the
  caller and the unset releases nothing. A statement-position call is the
  only shape that does what it says.

  Exempt: the structs module and `*.jq` scripts. Under <opts>.added_only only
  calls on newly added lines are flagged. A call that genuinely wants the
  subshell may be kept by marking it with a `# structs-lint: allow` comment
  on, or within three lines above, its line.

  Usage: structs_lint_no_subshell_let <opts> <files...>

  Returns 0 if no such calls are found, 1 otherwise (offenders printed to
  stderr).
DOC
structs_lint_no_subshell_let() {
  __structs_lint_no_subshell_let__opts="$1"
  __structs_lint_no_subshell_let__scanner="$(__structs_lint__scanner_for "$1")"
  shift

  __structs_lint__audit "$__structs_lint_no_subshell_let__scanner" subshell_let.awk "$@" && return 0

  __structs_lint_no_subshell_let__headline="$(__structs_lint__headline \
    "$__structs_lint_no_subshell_let__opts" \
    "@let and @unlet must not run in a subshell." \
    "New @let and @unlet calls must not run in a subshell."
  )"
  __structs_lint__reject_subshell_let "$__structs_lint_no_subshell_let__headline"
  return 1
}
