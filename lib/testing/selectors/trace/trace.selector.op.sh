#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/git/commits.sh" \
  "$SHELLOPS_DIR/lib/time/api.sh" \
  "$SHELLOPS_DIR/lib/testing/trace/location.sh"

:<<'DOC'
The trace map as a selector: a review selects the tests whose recorded
reads meet its diff against the commit the map was recorded at, and whose
recorded probes meet a file the diff adds. Trust ground_truth: the map is
what the tests were seen to touch, so it may be the reason a test is left
out. See lib/testing/selectors/api.sh for what the roles mean.

The map it reads is the newest one in the map directory whose commit is an
ancestor of the checked-out head and that is not older than the age limit.
The diff is against that commit, not the review's merge base: a review
branched before the map still diffs against the map's commit, so what
landed between costs precision in the safe direction. With no such map the
selector claims nothing, and every changed file falls to the next tier.
DOC

# The age past which a map is too old to select by, in days: a map that old
# speaks for a tree that has moved too far.
__trace__MAX_AGE_DAYS=7

__trace__SELECT="$SHELLOPS_DIR/lib/testing/selectors/trace/select.jq"

@selector.trace() {
  :<<'DOC'
The map is what the tests were seen to touch.
DOC
  @trust() {
    printf '%s\n' "$testing__selectors__TRUST_GROUND_TRUTH"
  }

  :<<'DOC'
Selects the tests whose recorded reads meet the diff from the map's commit to
the head, whose probes meet a file the diff adds, and the test files the
diff itself touches; claims the changed files the map holds a fact about
and the changed test files. Claims nothing, and selects nothing, when no
usable map is at hand.

args:
  $1  The changed files (struct array)
  $2  The context ({names, added, areas, suites, attached})
DOC
  @select() {
    __trace_select__map="$(__trace__usable_map)" || return 1
    if ! @defined "$__trace_select__map"; then
      log "testing/selectors: trace: no usable map; claiming nothing."
      __trace__nothing "$1"
      return 0
    fi

    __trace_select__commit="$(@get "$__trace_select__map" '.commit')"
    __trace_select__diff="$(git_diff_name_status "$__trace_select__commit" HEAD)" || return 1
    log "testing/selectors: trace: selecting against the map recorded at $(printf '%s' "$__trace_select__commit" | cut -c1-8)."
    @jq "$__trace__SELECT" "$__trace_select__map" \
      -L "$SHELLOPS_DIR/lib/testing/jq" \
      --argjson diff "$(@split "$__trace_select__diff")" \
      --argjson changed "$1" \
      --argjson suites "$(@get "$2" '.suites' "$(@obj)")"
  }
}

:<<'DOC'
The answer of a selector with nothing to say: no tests, no claims, every
changed file unclaimed.

args:
  $1  The changed files (struct array)
DOC
__trace__nothing() {
  @obj '.tests' "$(@obj)" '.claimed' "$(@arr)" '.unclaimed' "$1"
}

:<<'DOC'
Prints the newest map in the map directory the selector may select by: one
recorded at a commit that is an ancestor of the checked-out head, no older
than the age limit. Prints nothing when none qualifies. A map that does not
read, names no commit, or was recorded off the head's history is passed
over with a note.
DOC
__trace__usable_map() {
  __trace__usable_map__files="$(testing__trace__map_files | sort -r)"
  @defined "$__trace__usable_map__files" || return 0
  __trace__usable_map__cutoff="$(time_utc_timestamp_days_ago "$__trace__MAX_AGE_DAYS")"

  printf '%s\n' "$__trace__usable_map__files" | {
    while IFS= read -r __trace__usable_map__file; do
      @defined "$__trace__usable_map__file" || continue
      __trace__usable_map__map="$(__testing__trace__read "$__trace__usable_map__file")" || {
        log "testing/selectors: trace: skipping unreadable map $__trace__usable_map__file"
        continue
      }
      if @is_true "$(__trace__usable "$__trace__usable_map__map" "$__trace__usable_map__cutoff")"; then
        printf '%s\n' "$__trace__usable_map__map"
        exit 0
      fi
    done
    exit 0
  }
}

:<<'DOC'
Prints true when a map may be selected by: it names a commit that is an
ancestor of the checked-out head, and was recorded at or after the cutoff.

args:
  $1  The map
  $2  The cutoff timestamp (time_utc_timestamp form)
DOC
__trace__usable() {
  __trace__usable__commit="$(@get "$1" '.commit' '')"
  if ! @defined "$__trace__usable__commit"; then
    log "testing/selectors: trace: a map recorded outside CI names no commit; not selecting by it."
    @false
    return 0
  fi
  if [ "$(@get "$1" '.recorded_at')" \< "$2" ]; then
    log "testing/selectors: trace: the map at $(printf '%s' "$__trace__usable__commit" | cut -c1-8) is older than $__trace__MAX_AGE_DAYS days; not selecting by it."
    @false
    return 0
  fi
  if @is_false "$(git_is_ancestor "$__trace__usable__commit" HEAD)"; then
    log "testing/selectors: trace: the map at $(printf '%s' "$__trace__usable__commit" | cut -c1-8) is not in the head's history; not selecting by it."
    @false
    return 0
  fi
  @true
}
