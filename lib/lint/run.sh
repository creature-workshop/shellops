#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/args/api.sh" \
  "$SHELLOPS_DIR/lib/lint/checks.sh" \
  "$SHELLOPS_DIR/lib/lint/config.sh" \
  "$SHELLOPS_DIR/lib/lint/discovery.sh"

: <<'DOC'
Running the checks over a listing of files.

Every check runs and prints its findings before the verdict, so one run shows
everything there is to fix. A check that lint.json holds to new lines only
(`added_only`) is skipped in a full sweep and named once at the end, so nobody
wonders where it went.
DOC

: <<'DOC'
Runs the checks named in <selected> -- every check when it is empty -- over
the files in <listing>. Each check gets <opts> and only the files it reads.
When <opts>.added_only is true every check runs; otherwise the checks
<opts>.config lists under `added_only` are skipped and named.

Returns 0 when every check that ran found nothing, 1 otherwise. Findings go to
stderr as each check prints them.

Usage: lint_run <opts> <selected> <listing>
DOC
lint_run() {
  __lint_run__opts="$1"
  __lint_run__selected="$(@join "$2" ' ')"
  __lint_run__listing="$3"
  __lint_run__added_only="$(@option "$1" added_only false)"
  __lint_run__config="$(@get "$1" '.config' "$(@obj)")"
  __lint_run__deferred_checks="$(lint_config_added_only_checks "$__lint_run__config")"
  __lint_run__deferred="$(@join "$__lint_run__deferred_checks" ' ')"

  __lint_run__status=0
  __lint_run__skipped=""

  @foreach __lint_run__one "$(lint_registry_names)"

  if @defined "$__lint_run__skipped"; then
    log "ops lint: held to new lines only, per lint.json added_only:$__lint_run__skipped"
  fi

  return "$__lint_run__status"
}

: <<'DOC'
@foreach callback: runs the wrapped check <name> over the files it reads, when
it is selected and not skipped, and folds its result into the run's status.
DOC
__lint_run__one() {
  __lint_run__one__name="$(@unwrap "$1")"

  if @is_false "$(__lint_run__is_selected "$__lint_run__one__name")"; then
    return 0
  fi
  if @is_true "$(__lint_run__is_deferred "$__lint_run__one__name")"; then
    __lint_run__skipped="$__lint_run__skipped $__lint_run__one__name"
    return 0
  fi

  __lint_run__one__files="$(lint_files_for \
    "$__lint_run__listing" \
    "$(lint_check_languages "$__lint_run__one__name")" \
    "$(lint_check_scopes "$__lint_run__one__name")"
  )"
  @defined "$__lint_run__one__files" || return 0

  args_call_with_lines lint_check_run "$__lint_run__one__files" \
    "$__lint_run__one__name" "$__lint_run__opts" \
    || __lint_run__status=1
}

: <<'DOC'
Prints true when <name> is one of the selected checks, or when nothing was
selected and so every check runs.
DOC
__lint_run__is_selected() {
  if ! @defined "$__lint_run__selected"; then
    @true
    return 0
  fi

  case " $__lint_run__selected " in
    *" $1 "*) @true ;;
    *) @false ;;
  esac
}

: <<'DOC'
Prints true when <name> is held to new lines only and this is a full sweep,
false otherwise.
DOC
__lint_run__is_deferred() {
  if @is_true "$__lint_run__added_only"; then
    @false
    return 0
  fi

  case " $__lint_run__deferred " in
    *" $1 "*) @true ;;
    *) @false ;;
  esac
}
