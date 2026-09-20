#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/agents/headless/state.sh" \
  "$SHELLOPS_DIR/lib/agents/headless/process.sh"

:<<'FRAGMENT'
What a caller is told about a headless run: the record of one run in the
contract's shape, the summary of an agent that a listing shows, and the files
a run leaves behind.
FRAGMENT

__headless__REVIEW_URL="https?://[^[:space:]<>\"')]*/(-/merge_requests|pull)/[0-9]+"

:<<'FUN'
Prints what the CLI wrote for the run directory $1, nothing before it wrote
anything.
FUN
__headless__result() {
  if [ -f "$1/out" ]; then
    cat "$1/out"
  fi
}

:<<'FUN'
Prints the review URLs the run directory $1's output mentions, as an array
without repeats: the merge requests and pull requests the agent opened or
named. Empty when it mentions none.
FUN
__headless__reviews() {
  __headless__reviews__urls="$(@arr)"
  if [ ! -f "$1/out" ]; then
    printf '%s\n' "$__headless__reviews__urls"
    return 0
  fi
  while read -r __headless__reviews__url; do
    __headless__reviews__urls="$(@push "$__headless__reviews__urls" "$(@wrap "$__headless__reviews__url")")"
  done <<EOF
$(grep -oE "$__headless__REVIEW_URL" "$1/out" | sort -u)
EOF
  __headless__reviews__urls="$(@filter "$__headless__reviews__urls" '. != ""')"
  printf '%s\n' "$__headless__reviews__urls"
}

:<<'FUN'
Prints the record of the run directory $1 in the contract's shape: its id,
status, result and reviews, with the exit code once recorded and where the
output is.
FUN
__headless__record() {
  @obj \
    '.id'        "${1##*/}" \
    '.status'    "$(__headless__status "$1")" \
    '.result'    "$(__headless__result "$1")" \
    '.reviews'   "$(__headless__reviews "$1")" \
    '.exit_code' "$(__headless__exit_code "$1")" \
    '.log'       "$1/out"
}

:<<'FUN'
Prints the record of the agent $3 in the shape the listing actions read: its
id, the status of its latest run, that run's id, and its name. An agent with
no run yet is CREATING.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id
FUN
__headless__agent_record() {
  __headless__agent_record__dir="$(headless__agent_dir "$1" "$2" "$3")"
  __headless__agent_record__latest="$(__headless__run_ids "$__headless__agent_record__dir" | head -n 1)"
  __headless__agent_record__status=CREATING
  if @defined "$__headless__agent_record__latest"; then
    __headless__agent_record__status="$(__headless__status "$__headless__agent_record__dir/$__headless__agent_record__latest")"
  fi
  @obj \
    '.id'          "$3" \
    '.status'      "$__headless__agent_record__status" \
    '.latestRunId' "$__headless__agent_record__latest" \
    '.name'        "$(__headless__agent_name "$__headless__agent_record__dir")"
}

:<<'FUN'
Prints the array $1 with the files the run directory $2 holds as artifacts
pushed onto it, each a path and a size: the output and the errors, once each
exists.

args:
  $1  The artifacts so far
  $2  The run directory
FUN
__headless__artifacts_onto() {
  __headless__artifacts_onto__files="$1"
  for __headless__artifacts_onto__name in out err; do
    __headless__artifacts_onto__path="$2/$__headless__artifacts_onto__name"
    if [ -f "$__headless__artifacts_onto__path" ]; then
      __headless__artifacts_onto__size="$(wc -c < "$__headless__artifacts_onto__path" | tr -d ' ')"
      __headless__artifacts_onto__file="$(@obj \
        '.path' "$__headless__artifacts_onto__path" \
        '.size' "$__headless__artifacts_onto__size")"
      __headless__artifacts_onto__files="$(@push "$__headless__artifacts_onto__files" "$__headless__artifacts_onto__file")"
    fi
  done
  printf '%s\n' "$__headless__artifacts_onto__files"
}
