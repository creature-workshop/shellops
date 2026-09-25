#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/scheduler/_landing.sh"

: <<'FRAGMENT'
Performing what a tick decided, on the forge it read (ADR.16@global): the
queue's state rendered as the labels of ADR.2@scheduler, and a merge request
leaving the queue reported.

Under --dry-run every action is resolved and nothing is written, so a week of
ticks beside the shepherd says what the tick would have done without doing
any of it.

A merge request leaving the queue is reported and nothing more. The note that
tells its reviewer is the merge request's own record of the run, which is
built where the tick's events are (OPS-1339).
FRAGMENT

: <<'PUB_CONST'
How an action turned out: performed, skipped because the fact it rested on
had moved, or resolved and left unwritten under --dry-run.
PUB_CONST
@enum scheduler__landing__OUTCOME PERFORMED SKIPPED DRY_RUN=dry-run

: <<'PUB_FUN'
Performs <actions> on the forge in the order they were given, and prints what
it did: each action with .outcome, and .reason on one it skipped. Fails,
printing what it performed up to that point, when the forge refuses a write,
so the tick reports the same way whether it finished or not.

  scheduler__landing__act "$options" "$(scheduler__landing__decide "$snapshot")"
  -> [{"action":"label","iid":12,...,"outcome":"performed"},
      {"action":"merge","iid":12,...,"outcome":"skipped","reason":"its head moved"}]

args:
  $1  The options (scheduler__landing__options)
  $2  The actions (scheduler__landing__decide)
PUB_FUN
scheduler__landing__act() {
  __scheduler__landing__act__leased "$1" || return 1

  __scheduler__landing__act__done="$(@reduce __scheduler__landing__act__step "$2" "$(@obj '.performed' "$(@arr)" '.refused' '')" "$1")"
  printf '%s\n' "$(@get "$__scheduler__landing__act__done" '.performed')"

  @defined "$(@get "$__scheduler__landing__act__done" '.refused' '')" && return 1
  return 0
}

: <<'FUN'
Returns 0 when the tick may write: it holds a lease, or it is writing nothing
at all. Otherwise says the lease is missing and returns 1, since the tick's
git writes land only beside one (ADR.4@scheduler).
FUN
__scheduler__landing__act__leased() {
  if @is_true "$(@get "$1" '.dry_run' false)"; then
    return 0
  fi
  if @defined "$(@get "$1" '.lease.ref' '')"; then
    return 0
  fi

  error "scheduler landing: a tick writes under its queue's lease, and these options carry none"
  return 1
}

: <<'FUN'
@reduce callback: prints <acc> with the <action> performed and recorded, and
<acc> untouched once a write has been refused, so the actions after the one
that failed are left to the next tick.

args:
  $1  The accumulator ({performed, refused})
  $2  The action
  $3  The options
FUN
__scheduler__landing__act__step() {
  if @defined "$(@get "$1" '.refused' '')"; then
    printf '%s\n' "$1"
    return 0
  fi

  if ! __scheduler__landing__act__step__outcome="$(__scheduler__landing__act__perform "$3" "$2")"; then
    @set "$1" '.refused' "$(@get "$2" '.action')"
    return 0
  fi

  @set "$1" '.performed' "$(@push "$(@get "$1" '.performed')" "$(@merge "$2" "$__scheduler__landing__act__step__outcome")")"
}

: <<'FUN'
Prints how the one <action> turned out, having performed it: .outcome, and
.reason for one whose fact had moved. Fails when the forge refused the write,
or when the action is one the adaptor cannot perform.

args:
  $1  The options
  $2  The action
FUN
__scheduler__landing__act__perform() {
  case "$(@get "$2" '.action')" in
    "$scheduler__landing__PERFORMS_SKIP") __scheduler__landing__act__skip "$1" "$2" ;;
    "$scheduler__landing__PERFORMS_LABEL") __scheduler__landing__act__label "$1" "$2" ;;
    "$scheduler__landing__PERFORMS_LEAVE") __scheduler__landing__act__leave "$1" "$2" ;;
    *) __scheduler__landing__act__unknown "$(@get "$2" '.action')" ;;
  esac
}

: <<'FUN'
Fails naming the <action> the adaptor cannot perform.
FUN
__scheduler__landing__act__unknown() {
  error "scheduler landing: an action the adaptor cannot perform: $1"
  return 1
}

: <<'FUN'
Says the repository is left alone this tick, and writes nothing.
FUN
__scheduler__landing__act__skip() {
  log "scheduler landing: a release commit is about to land; leaving the repository alone."
  @obj '.outcome' "$scheduler__landing__OUTCOME_PERFORMED"
}

: <<'FUN'
Renders the queue's state on the merge request: the state <action> names
goes on and the other two come off, in one change. A label rests on no fact
of the forge, so it is written with no check (ADR.4@scheduler).
FUN
__scheduler__landing__act__label() {
  __scheduler__landing__act__label__label="$(@get "$2" '.label')"
  __scheduler__landing__act__label__off="$(@filter "$(@enum_values scheduler__landing__STATE)" ". != \"$__scheduler__landing__act__label__label\"")"

  __scheduler__landing__performed "$1" \
    "label !$(@get "$2" '.iid') $__scheduler__landing__act__label__label" \
    forge__reconcile_review_labels \
    "$(__scheduler__landing__act__for "$1" "$2")" \
    "$(@arr "$__scheduler__landing__act__label__label")" \
    "$__scheduler__landing__act__label__off"
}

: <<'FUN'
Reports that the merge request has left the queue, and why. The state it
leaves in is the label beside this action; the note that tells its reviewer
is built with the tick's events (OPS-1339), so nothing is written here.
FUN
__scheduler__landing__act__leave() {
  log "scheduler landing: !$(@get "$2" '.iid') leaves the queue: $(@get "$2" '.reason')"
  @obj '.outcome' "$scheduler__landing__OUTCOME_PERFORMED"
}

: <<'FUN'
Prints the options addressed at the merge request the <action> concerns.
FUN
__scheduler__landing__act__for() {
  @set "$1" '.review_number' "$(@get "$2" '.iid')"
}

: <<'FUN'
Prints the outcome of a write the tick made, or would have made: runs the
command after <sentence> and says it was performed, and under --dry-run says
what it would have done and writes nothing. Fails when the command fails.

args:
  $1     The options
  $2     What the write does, as a sentence
  $3...  The command that writes
FUN
__scheduler__landing__performed() {
  __scheduler__landing__performed__options="$1"
  __scheduler__landing__performed__sentence="$2"
  shift 2

  if @is_true "$(@get "$__scheduler__landing__performed__options" '.dry_run' false)"; then
    log "scheduler landing: would $__scheduler__landing__performed__sentence"
    @obj '.outcome' "$scheduler__landing__OUTCOME_DRY_RUN"
    return 0
  fi

  "$@" > /dev/null || return 1
  log "scheduler landing: $__scheduler__landing__performed__sentence"
  @obj '.outcome' "$scheduler__landing__OUTCOME_PERFORMED"
}

: <<'FUN'
Prints the outcome of an action left undone because the fact it rested on had
moved, with <reason> as what had.
FUN
__scheduler__landing__skipped() {
  @obj '.outcome' "$scheduler__landing__OUTCOME_SKIPPED" '.reason' "$1"
}
