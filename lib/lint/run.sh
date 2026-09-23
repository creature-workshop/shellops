#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/args/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/lint/checks.sh" \
  "$SHELLOPS_DIR/lib/lint/config.sh" \
  "$SHELLOPS_DIR/lib/lint/discovery.sh"

: <<'MODULE'
Running the checks over a listing of files.

Every check runs and prints its findings before the verdict, so one run shows
everything there is to fix. A check that lint.json holds to new lines only
(`added_only`) is skipped in a full sweep and named once at the end, so nobody
wonders where it went.
MODULE

: <<'PUB_FUN'
Runs the checks named in <selected> -- every check when it is empty -- over
the files in <listing>. Each check gets <opts> and only the files it reads.
When <opts>.added_only is true every check runs and only its findings on
added lines count; otherwise the checks <opts>.config lists under
`added_only` are skipped and named.

Returns 0 when every check that ran found nothing, 1 otherwise. Findings go to
stderr as each check prints them.

Usage: lint__run <opts> <selected> <listing>
PUB_FUN
lint__run() {
  __lint__run__opts="$1"
  __lint__run__selected="$(@join "$2" ' ')"
  __lint__run__listing="$3"
  __lint__run__added_only="$(@option "$1" added_only false)"
  __lint__run__config="$(@get "$1" '.config' "$(@obj)")"
  __lint__run__deferred_checks="$(lint__config_added_only_checks "$__lint__run__config")"
  __lint__run__deferred="$(@join "$__lint__run__deferred_checks" ' ')"

  __lint__RUN_STATUS=0
  __lint__RUN_SKIPPED=""

  @foreach __lint__run__one "$(lint__registry_names)"

  if @defined "$__lint__RUN_SKIPPED"; then
    log "ops lint: held to new lines only, per lint.json added_only:$__lint__RUN_SKIPPED"
  fi

  return "$__lint__RUN_STATUS"
}

: <<'FUN'
@foreach callback: runs the wrapped check <name> over the files it reads, when
it is selected and not skipped, and folds its result into the run's status.
FUN
__lint__run__one() {
  __lint__run__one__name="$(@unwrap "$1")"

  if @is_false "$(__lint__run__is_selected "$__lint__run__one__name")"; then
    return 0
  fi
  if @is_true "$(__lint__run__is_deferred "$__lint__run__one__name")"; then
    __lint__RUN_SKIPPED="$__lint__RUN_SKIPPED $__lint__run__one__name"
    return 0
  fi

  __lint__run__one__files="$(lint__files_for \
    "$__lint__run__listing" \
    "$(lint__check_languages "$__lint__run__one__name")" \
    "$(lint__check_scopes "$__lint__run__one__name")"
  )"
  @defined "$__lint__run__one__files" || return 0

  if @is_true "$__lint__run__added_only"; then
    __lint__run__on_added_lines "$__lint__run__one__name" "$__lint__run__one__files" \
      || __lint__RUN_STATUS=1
  else
    __lint__run__whole "$__lint__run__one__name" "$__lint__run__one__files" \
      || __lint__RUN_STATUS=1
  fi
}

: <<'FUN'
Runs the check <name> over <files>, its findings followed by its verdict when
it has any. Returns what the check returns.

Usage: __lint__run__whole <name> <files>
FUN
__lint__run__whole() {
  args__call_with_lines lint__check_run "$2" "$1" "$__lint__run__opts" && return 0

  lint__check_verdict "$1"
  return 1
}

: <<'FUN'
Runs the check <name> over <files> and reports only the findings on lines the
staged diff added, with the check's verdict when one stays. The check reads
the working tree, so a file staged in part is judged by the tree.

Returns 1 when a finding stays, 0 otherwise.

Usage: __lint__run__on_added_lines <name> <files>
FUN
__lint__run__on_added_lines() {
  __lint__run__on_added_lines__findings="$(
    args__call_with_lines lint__check_run "$2" "$1" "$__lint__run__opts" 2>&1 \
      || true
  )"
  __lint__run__on_added_lines__kept="$(
    printf '%s\n' "$__lint__run__on_added_lines__findings" \
      | awk \
        -v added="$(args__call_with_lines __lint__run__added_lines "$2")" \
        -f "$SHELLOPS_DIR/lib/lint/added_only_filter.awk"
  )"
  @defined "$__lint__run__on_added_lines__kept" || return 0

  log "$__lint__run__on_added_lines__kept"
  lint__check_verdict "$1"
  return 1
}

: <<'FUN'
Prints "<file>\t<line>" for every line the staged diff added to each of
<files...>, under both the spelling given and the index's, since a check
prints whichever it read.
FUN
__lint__run__added_lines() {
  for __lint__run__added_lines__file in "$@"; do
    git__staged_added_lines "$__lint__run__added_lines__file" \
      | __lint__run__added_line_keys \
        "$__lint__run__added_lines__file" \
        "$(git__index_path "$__lint__run__added_lines__file")"
  done
}

: <<'FUN'
Reads line numbers on stdin and prints each as "<given>\t<line>" and
"<indexed>\t<line>".
FUN
__lint__run__added_line_keys() {
  while IFS= read -r __lint__run__added_line_keys__line; do
    printf '%s\t%s\n%s\t%s\n' \
      "$1" "$__lint__run__added_line_keys__line" \
      "$2" "$__lint__run__added_line_keys__line"
  done
}

: <<'FUN'
Prints true when <name> is one of the selected checks, or when nothing was
selected and so every check runs.
FUN
__lint__run__is_selected() {
  if ! @defined "$__lint__run__selected"; then
    @true
    return 0
  fi

  case " $__lint__run__selected " in
    *" $1 "*) @true ;;
    *) @false ;;
  esac
}

: <<'FUN'
Prints true when <name> is held to new lines only and this is a full sweep,
false otherwise.
FUN
__lint__run__is_deferred() {
  if @is_true "$__lint__run__added_only"; then
    @false
    return 0
  fi

  case " $__lint__run__deferred " in
    *" $1 "*) @true ;;
    *) @false ;;
  esac
}
