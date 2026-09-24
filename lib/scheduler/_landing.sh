#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/queue/api.sh"

: <<'FRAGMENT'
The landing queue's tick logic: which open merge requests are in the queue,
which is its head, and what one tick does about each, from a snapshot and
the queue's transitions alone. lib/scheduler/api.sh says what a snapshot
and an action carry.

A merge request is in one of three states, the labels the tick renders
(ADR.2@scheduler), and each tick judges one event for it, the first that
holds in this order:

  stacked      its target is not the trunk
  unapproved   the approval rules do not hold on its head
  conflicts    it does not rebase cleanly onto the trunk
  red          its landing run on this head failed
  behind       it is in the queue, behind the head
  head         it is the head of the queue, the queue being the rest in
               the order of the discipline the table names (ADR.19@global)

The transitions table, landing.transitions.json beside this file, is the
queue's topology as data: one row per event, with the state the merge
request goes to and the actions the adaptor performs. A tick walks it. The
label is set when the state changes, leaving the queue is reported once
when a state in the queue goes to reviewing, and the row's actions follow,
each carrying the event as its rule. A table with a row missing fails the
tick rather than guessing. A release commit about to land skips the
repository before anything is judged.

A label is set only when the snapshot's differs, so a snapshot that already
matches the decision yields no actions.
FRAGMENT

@enum scheduler__landing__STATE \
  REVIEWING=scheduler/reviewing \
  WAITING=scheduler/awaiting-merge \
  HEAD=scheduler/next-merge

@enum scheduler__landing__EVENT STACKED UNAPPROVED CONFLICTS RED BEHIND HEAD

# CONST: The transitions the landing queue ships with.
__scheduler__landing__TRANSITIONS="$SHELLOPS_DIR/lib/scheduler/landing.transitions.json"

# CONST: What a transitions table must carry.
__scheduler__landing__SCHEMA="$SHELLOPS_DIR/lib/scheduler/transitions.schema.json"

: <<'PUB_FUN'
Prints the landing queue's transitions, checked: the table validates against
its schema, names a discipline the queue kind knows, and holds exactly one
row per event, each going to a state. Fails naming every problem found.

  scheduler__landing__transitions
  -> {"queue":"landing","discipline":"priority","transitions":[...]}
PUB_FUN
scheduler__landing__transitions() {
  __scheduler__landing__transitions__table="$(@load "$__scheduler__landing__TRANSITIONS" "$__scheduler__landing__SCHEMA")" || return 1
  __scheduler__landing__transitions__problems="$(__scheduler__landing__problems "$__scheduler__landing__transitions__table")"
  if ! @is_zero "$(@len "$__scheduler__landing__transitions__problems")"; then
    @foreach __scheduler__landing__report "$__scheduler__landing__transitions__problems"
    return 1
  fi

  printf '%s\n' "$__scheduler__landing__transitions__table"
}

: <<'PUB_FUN'
Prints the actions one tick takes on the landing queue, as a struct array in
the order the adaptor performs them, from <snapshot>. Empty when the forge
already matches the decision. Fails when the transitions table is not fit
to walk.

  scheduler__landing__decide "$snapshot"
  -> [{"action":"label","iid":12,"rule":"head","facts":{"from":""},
       "label":"scheduler/next-merge"}]

args:
  $1  The snapshot (lib/scheduler/api.sh)
PUB_FUN
scheduler__landing__decide() {
  if @is_true "$(@get "$1" '.trunk.release_pending' false)"; then
    __scheduler__landing__skip
    return 0
  fi
  __scheduler__landing__decide__table="$(scheduler__landing__transitions)" || return 1

  __scheduler__landing__decide__requests="$(@get "$1" '.merge_requests' "$(@arr)")"
  __scheduler__landing__decide__judged="$(@map __scheduler__landing__judge "$__scheduler__landing__decide__requests" "$1")"
  __scheduler__landing__decide__in="$(@filter "$__scheduler__landing__decide__judged" '.event == ""')"
  __scheduler__landing__decide__out="$(@filter "$__scheduler__landing__decide__judged" '.event != ""')"
  __scheduler__landing__decide__discipline="$(@get "$__scheduler__landing__decide__table" '.discipline')"
  __scheduler__landing__decide__queue="$(queue__order "$__scheduler__landing__decide__discipline" "$__scheduler__landing__decide__in")"
  __scheduler__landing__decide__placed="$(@mapi __scheduler__landing__place "$__scheduler__landing__decide__queue")"
  __scheduler__landing__decide__walk="$(@concat "$__scheduler__landing__decide__placed" "$__scheduler__landing__decide__out")"

  @reduce __scheduler__landing__step "$__scheduler__landing__decide__walk" "$(@arr)" "$__scheduler__landing__decide__table" "$1"
}

: <<'FUN'
Prints the one action of a tick that finds a release commit about to land:
the repository is skipped.
FUN
__scheduler__landing__skip() {
  __scheduler__landing__skip__action="$(__scheduler__landing__action skip null release-pending "$(@obj)")"
  @arr "$__scheduler__landing__skip__action"
}

: <<'FUN'
@map callback: prints the merge request <mr> judged against <snapshot>, with
.event the membership event that puts it out of the queue, or empty when it
is in, and .ready_at, when it became ready, for the discipline to order by.
FUN
__scheduler__landing__judge() {
  __scheduler__landing__judge__event="$(__scheduler__landing__membership "$1" "$2")"
  @set "$1" \
    '.event' "$__scheduler__landing__judge__event" \
    '.ready_at' "$(@get "$1" '.approved_at' 0)"
}

: <<'FUN'
@mapi callback: prints the queued merge request <mr> at <index> with its
event: head for the first, behind for the rest.
FUN
__scheduler__landing__place() {
  if @is_zero "$2"; then
    @set "$1" '.event' "$scheduler__landing__EVENT_HEAD"
    return 0
  fi

  @set "$1" '.event' "$scheduler__landing__EVENT_BEHIND"
}

: <<'FUN'
Prints the membership event of the merge request <mr> against <snapshot>,
the first that holds of stacked, unapproved, conflicts and red, or nothing
when it is in the queue.
FUN
__scheduler__landing__membership() {
  if [ "$(@get "$1" '.target' '')" != "$(@get "$2" '.trunk.branch' '')" ]; then
    printf '%s\n' "$scheduler__landing__EVENT_STACKED"
    return 0
  fi
  if ! @is_true "$(@get "$1" '.approved' false)"; then
    printf '%s\n' "$scheduler__landing__EVENT_UNAPPROVED"
    return 0
  fi
  if ! @is_true "$(@get "$1" '.rebases_cleanly' false)"; then
    printf '%s\n' "$scheduler__landing__EVENT_CONFLICTS"
    return 0
  fi
  if @is_true "$(__scheduler__landing__red_on_head "$1")"; then
    printf '%s\n' "$scheduler__landing__EVENT_RED"
    return 0
  fi

  printf '\n'
}

: <<'FUN'
Prints true when the merge request <mr>'s landing run is on its head and
failed: this head's verdict, not an older head's.
FUN
__scheduler__landing__red_on_head() {
  if ! @is_true "$(__scheduler__landing__has_run "$1")"; then
    @false
    return 0
  fi
  if [ "$(@get "$1" '.run.sha' '')" != "$(@get "$1" '.head' '')" ]; then
    @false
    return 0
  fi

  @succeeds [ "$(@get "$1" '.run.status' '')" = failed ]
}

: <<'FUN'
Prints true when the merge request <mr> has a landing run at all.
FUN
__scheduler__landing__has_run() {
  @succeeds @defined "$(@get "$1" '.run.sha' '')"
}

: <<'FUN'
@reduce callback: prints <acc> with the actions the transitions <table>
give the judged merge request <mr> against <snapshot>: the label when its
state changes, its leaving reported when a state in the queue goes to
reviewing, then the row's actions.
FUN
__scheduler__landing__step() {
  __scheduler__landing__step__event="$(@get "$2" '.event')"
  __scheduler__landing__step__row="$(__scheduler__landing__row "$3" "$__scheduler__landing__step__event")"
  __scheduler__landing__step__to="$(@get "$__scheduler__landing__step__row" '.to')"

  __scheduler__landing__step__acc="$(__scheduler__landing__label_action "$1" "$2" "$__scheduler__landing__step__to" "$__scheduler__landing__step__event")"
  __scheduler__landing__step__acc="$(__scheduler__landing__leave_action "$__scheduler__landing__step__acc" "$2" "$__scheduler__landing__step__to" "$__scheduler__landing__step__event")"
  @reduce __scheduler__landing__perform "$(@get "$__scheduler__landing__step__row" '.actions')" "$__scheduler__landing__step__acc" "$2" "$4" "$__scheduler__landing__step__event"
}

: <<'FUN'
Prints the row of <table> for <event>.
FUN
__scheduler__landing__row() {
  @find __scheduler__landing__row_for "$(@get "$1" '.transitions')" "$2"
}

: <<'FUN'
@find callback: returns 0 when the row <row> answers <event>.
FUN
__scheduler__landing__row_for() {
  [ "$(@get "$1" '.event' '')" = "$2" ]
}

: <<'FUN'
@reduce callback: prints <acc> with the action a row names as <name> built
for the merge request <mr> against <snapshot>, under the rule <event>. Fails
naming an action no row may name.
FUN
__scheduler__landing__perform() {
  __scheduler__landing__perform__name="$(@unwrap "$2")"
  case "$__scheduler__landing__perform__name" in
    *) __scheduler__landing__unknown_action "$__scheduler__landing__perform__name" "$5" ;;
  esac
}

: <<'FUN'
Fails naming the action <name> the row for <event> asks for, which the tick
cannot build.
FUN
__scheduler__landing__unknown_action() {
  log "scheduler landing: the row for $2 names an action the tick cannot build: $1"
  return 1
}

: <<'FUN'
Prints <acc> with a label action for <mr> when the label it carries is not
<label>, under <rule>; <acc> unchanged when it already is.
FUN
__scheduler__landing__label_action() {
  __scheduler__landing__label_action__from="$(@get "$2" '.label' '')"
  if [ "$__scheduler__landing__label_action__from" = "$3" ]; then
    printf '%s\n' "$1"
    return 0
  fi

  __scheduler__landing__label_action__facts="$(@obj '.from' "$__scheduler__landing__label_action__from")"
  __scheduler__landing__label_action__action="$(__scheduler__landing__action label "$(@get "$2" '.iid')" "$4" "$__scheduler__landing__label_action__facts" '.label' "$3")"
  @push "$1" "$__scheduler__landing__label_action__action"
}

: <<'FUN'
Prints <acc> with a leave action for <mr> when the label it carries had it
in the queue and its state <to> is reviewing, so leaving is reported once,
with <event> as the reason; <acc> unchanged otherwise.
FUN
__scheduler__landing__leave_action() {
  __scheduler__landing__leave_action__from="$(@get "$2" '.label' '')"
  if [ "$3" != "$scheduler__landing__STATE_REVIEWING" ]; then
    printf '%s\n' "$1"
    return 0
  fi
  if [ "$__scheduler__landing__leave_action__from" != "$scheduler__landing__STATE_WAITING" ] \
    && [ "$__scheduler__landing__leave_action__from" != "$scheduler__landing__STATE_HEAD" ]; then
    printf '%s\n' "$1"
    return 0
  fi

  __scheduler__landing__leave_action__facts="$(@obj '.from' "$__scheduler__landing__leave_action__from" '.head' "$(@get "$2" '.head')")"
  __scheduler__landing__leave_action__action="$(__scheduler__landing__action leave "$(@get "$2" '.iid')" "$4" "$__scheduler__landing__leave_action__facts" '.reason' "$4")"
  @push "$1" "$__scheduler__landing__leave_action__action"
}

: <<'FUN'
Prints one action: <action> on the merge request <iid> (null for the
repository), under <rule>, with <facts>, and any path and value pairs that
follow set on it.

  __scheduler__landing__action label 12 head "$facts" '.label' scheduler/next-merge
  -> {"action":"label","iid":12,"rule":"head","facts":{...},"label":"scheduler/next-merge"}
FUN
__scheduler__landing__action() {
  __scheduler__landing__action__action="$(@obj '.action' "$1" '.iid' "$2" '.rule' "$3" '.facts' "$4")"
  shift 4
  if [ $# -eq 0 ]; then
    printf '%s\n' "$__scheduler__landing__action__action"
    return 0
  fi

  @set "$__scheduler__landing__action__action" "$@"
}

: <<'FUN'
Prints the problems with the transitions <table>, as a struct array of
messages: a discipline the queue kind does not know, an event with no row
or more than one, a row naming an event or a state the queue does not
have. Empty when the table is fit to walk.
FUN
__scheduler__landing__problems() {
  __scheduler__landing__problems__acc="$(__scheduler__landing__discipline_problem "$(@arr)" "$1")"
  __scheduler__landing__problems__acc="$(@reduce __scheduler__landing__event_problem "$(@enum_values scheduler__landing__EVENT)" "$__scheduler__landing__problems__acc" "$1")"
  @reduce __scheduler__landing__row_problem "$(@get "$1" '.transitions')" "$__scheduler__landing__problems__acc"
}

: <<'FUN'
Prints <acc> with a problem when the <table>'s discipline is not one the
queue kind loaded.
FUN
__scheduler__landing__discipline_problem() {
  __scheduler__landing__discipline_problem__name="$(@get "$2" '.discipline' '')"
  if @is_true "$(@any __scheduler__landing__is_word "$(queue__names)" "$__scheduler__landing__discipline_problem__name")"; then
    printf '%s\n' "$1"
    return 0
  fi

  @push "$1" "$(@wrap "the discipline is not one the queue kind knows: $__scheduler__landing__discipline_problem__name")"
}

: <<'FUN'
@any callback: returns 0 when the wrapped <word> is <name>.
FUN
__scheduler__landing__is_word() {
  [ "$(@unwrap "$1")" = "$2" ]
}

: <<'FUN'
@reduce callback: prints <acc> with a problem when the wrapped <event> has
no row in <table>, or more than one.
FUN
__scheduler__landing__event_problem() {
  __scheduler__landing__event_problem__event="$(@unwrap "$2")"
  __scheduler__landing__event_problem__count="$(@reduce __scheduler__landing__count_rows "$(@get "$3" '.transitions')" 0 "$__scheduler__landing__event_problem__event")"
  if [ "$__scheduler__landing__event_problem__count" -eq 1 ]; then
    printf '%s\n' "$1"
    return 0
  fi

  @push "$1" "$(@wrap "the event $__scheduler__landing__event_problem__event has $__scheduler__landing__event_problem__count rows, not one")"
}

: <<'FUN'
@reduce callback: prints <count> plus one when the row <row> answers
<event>.
FUN
__scheduler__landing__count_rows() {
  if [ "$(@get "$2" '.event' '')" = "$3" ]; then
    printf '%s\n' "$(( $1 + 1 ))"
    return 0
  fi

  printf '%s\n' "$1"
}

: <<'FUN'
@reduce callback: prints <acc> with a problem for each of the row <row>'s
event and state that the queue does not have.
FUN
__scheduler__landing__row_problem() {
  __scheduler__landing__row_problem__acc="$1"
  __scheduler__landing__row_problem__event="$(@get "$2" '.event' '')"
  __scheduler__landing__row_problem__to="$(@get "$2" '.to' '')"
  if ! @enum_check scheduler__landing__EVENT "$__scheduler__landing__row_problem__event" >/dev/null 2>&1; then
    __scheduler__landing__row_problem__acc="$(@push "$__scheduler__landing__row_problem__acc" "$(@wrap "a row names an event the queue does not judge: $__scheduler__landing__row_problem__event")")"
  fi
  if ! @enum_check scheduler__landing__STATE "$__scheduler__landing__row_problem__to" >/dev/null 2>&1; then
    __scheduler__landing__row_problem__acc="$(@push "$__scheduler__landing__row_problem__acc" "$(@wrap "a row goes to a state the queue does not have: $__scheduler__landing__row_problem__to")")"
  fi

  printf '%s\n' "$__scheduler__landing__row_problem__acc"
}

: <<'FUN'
@foreach callback: logs the wrapped problem <message>.
FUN
__scheduler__landing__report() {
  log "scheduler landing: $(@unwrap "$1")"
}
