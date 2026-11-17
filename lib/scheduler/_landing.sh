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
  off-base     it is the head, and its base is not the trunk's
  unrun        it is the head on the base, with no run of this head there
  running      it is the head, and its run on the base is running
  green        it is the head, and its run on the base succeeded
  canceled     it is the head, and its run on the base was cancelled

The head is the first of the queue in the order of the discipline the table
names (ADR.19@global). The transitions table, landing.transitions.yaml
beside this file, is the queue's topology as data: one row per event, with
the state the merge request goes to and the actions the adaptor performs. A
tick walks it. The label is set when the state changes, leaving the queue
is reported once when a state in the queue goes to reviewing, and the row's
actions follow, each carrying the event as its rule: a stale run of the
head is cancelled, a run a merge request off the head still has is
cancelled, the head is rebased, its run started, or it is merged. A table
with a row missing, or a row naming an action the tick cannot build, fails
the tick rather than guessing.

A label is set only when the snapshot's differs, and a run is cancelled only
while it runs, so a snapshot that already matches the decision yields no
actions.
FRAGMENT

@enum scheduler__landing__STATE \
  REVIEWING=scheduler/reviewing \
  WAITING=scheduler/awaiting-merge \
  HEAD=scheduler/next-merge

@enum scheduler__landing__EVENT \
  STACKED UNAPPROVED CONFLICTS RED BEHIND \
  OFF_BASE=off-base UNRUN RUNNING GREEN CANCELED

@enum scheduler__landing__ACTION \
  CANCEL_STALE_RUN=cancel_stale_run CANCEL_RUN=cancel_run REBASE START_RUN=start_run MERGE

: <<'PUB_CONST'
What an action asks the adaptor to perform, the .action a tick emits
(lib/scheduler/api.sh). A row's own vocabulary, scheduler__landing__ACTION,
is rendered into this one: a stale run and a run off the head are both a
cancel_run to the adaptor.
PUB_CONST
@enum scheduler__landing__PERFORMS \
  LABEL LEAVE CANCEL_RUN=cancel_run REBASE START_RUN=start_run MERGE

@enum scheduler__landing__STATUS RUNNING SUCCESS FAILED CANCELED

# CONST: The transitions the landing queue ships with.
__scheduler__landing__TRANSITIONS="$SHELLOPS_DIR/lib/scheduler/landing.transitions.yaml"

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
  __scheduler__landing__transitions__table="$(__scheduler__landing__load "$__scheduler__landing__TRANSITIONS")" || return 1
  __scheduler__landing__transitions__problems="$(__scheduler__landing__problems "$__scheduler__landing__transitions__table")"
  if @len __scheduler__landing__transitions__count "$__scheduler__landing__transitions__problems"; ! @is_zero "$__scheduler__landing__transitions__count"; then
    @foreach __scheduler__landing__report "$__scheduler__landing__transitions__problems"
    return 1
  fi

  println "$__scheduler__landing__transitions__table"
}

: <<'PUB_FUN'
Prints the actions one tick takes on the landing queue, as a struct array in
the order the adaptor performs them, from <snapshot>. Empty when the forge
already matches the decision. Fails when the transitions table is not fit
to walk.

  scheduler__landing__decide "$snapshot"
  -> [{"action":"label","iid":12,"rule":"unrun","facts":{"from":""},
       "label":"scheduler/next-merge"},
      {"action":"start_run","iid":12,"rule":"unrun","facts":{...},"head":"h1"}]

args:
  $1  The snapshot (lib/scheduler/api.sh)
PUB_FUN
scheduler__landing__decide() {
  __scheduler__landing__decide__table="$(scheduler__landing__transitions)" || return 1
  @arr __scheduler__landing__decide__merge_requests
  @get __scheduler__landing__decide__requests "$1" '.merge_requests' "$__scheduler__landing__decide__merge_requests"
  @arr __scheduler__landing__decide__empty_problems
  @reduce __scheduler__landing__decide__problems __scheduler__landing__status_problem "$__scheduler__landing__decide__requests" "$__scheduler__landing__decide__empty_problems"
  if @len __scheduler__landing__decide__count "$__scheduler__landing__decide__problems"; ! @is_zero "$__scheduler__landing__decide__count"; then
    @foreach __scheduler__landing__report "$__scheduler__landing__decide__problems"
    return 1
  fi

  @map __scheduler__landing__decide__judged __scheduler__landing__judge "$__scheduler__landing__decide__requests" "$1"
  @filter __scheduler__landing__decide__in "$__scheduler__landing__decide__judged" silt__text_is .event ''
  @filter __scheduler__landing__decide__out "$__scheduler__landing__decide__judged" silt__text_is_not .event ''
  @get __scheduler__landing__decide__discipline "$__scheduler__landing__decide__table" '.discipline'
  __scheduler__landing__decide__queue="$(queue__order "$__scheduler__landing__decide__discipline" "$__scheduler__landing__decide__in")"
  @mapi __scheduler__landing__decide__placed __scheduler__landing__place "$__scheduler__landing__decide__queue" "$1" || return 1
  @concat __scheduler__landing__decide__walk "$__scheduler__landing__decide__placed" "$__scheduler__landing__decide__out"

  @arr __scheduler__landing__decide__empty_out
  @reduce __scheduler__landing__decide__out __scheduler__landing__step "$__scheduler__landing__decide__walk" "$__scheduler__landing__decide__empty_out" "$__scheduler__landing__decide__table" "$1"
  println "$__scheduler__landing__decide__out"
}

: <<'FUN'
@map callback: gives back the merge request <mr> judged against <snapshot>, with
.event the membership event that puts it out of the queue, or empty when it
is in, and .ready_at, when it became ready, for the discipline to order by.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__judge() {
  __scheduler__landing__judge__event="$(__scheduler__landing__membership "$2" "$3")"
  @get __scheduler__landing__judge__approved_at "$2" '.approved_at' 0
  @set "$1" "$2" \
    '.event' "$__scheduler__landing__judge__event" \
    '.ready_at' "$__scheduler__landing__judge__approved_at"
}

: <<'FUN'
@mapi callback: gives back the queued merge request <mr> at <index> with its
event: the head's run event for the first, against <snapshot>, and behind
for the rest.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__place() {
  if @is_zero "$3"; then
    __scheduler__landing__place__event="$(__scheduler__landing__head_event "$2" "$4")" || return 1
    @set "$1" "$2" '.event' "$__scheduler__landing__place__event"
    return 0
  fi

  @set "$1" "$2" '.event' "$scheduler__landing__EVENT_BEHIND"
}

: <<'FUN'
Prints the membership event of the merge request <mr> against <snapshot>,
the first that holds of stacked, unapproved, conflicts and red, or nothing
when it is in the queue.
FUN
__scheduler__landing__membership() {
  if @get __scheduler__landing__membership__target "$1" '.target' ''; @get __scheduler__landing__membership__branch "$2" '.trunk.branch' ''; [ "$__scheduler__landing__membership__target" != "$__scheduler__landing__membership__branch" ]; then
    println "$scheduler__landing__EVENT_STACKED"
    return 0
  fi
  if @get __scheduler__landing__membership__approved "$1" '.approved' false; ! @is_true "$__scheduler__landing__membership__approved"; then
    println "$scheduler__landing__EVENT_UNAPPROVED"
    return 0
  fi
  if @get __scheduler__landing__membership__rebases_cleanly "$1" '.rebases_cleanly' false; ! @is_true "$__scheduler__landing__membership__rebases_cleanly"; then
    println "$scheduler__landing__EVENT_CONFLICTS"
    return 0
  fi
  if @is_true "$(__scheduler__landing__red_on_head "$1")"; then
    println "$scheduler__landing__EVENT_RED"
    return 0
  fi

  printf '\n'
}

: <<'FUN'
Prints the head <mr>'s run event against <snapshot>: off-base when its base
is not the trunk's, unrun when no run of this head is on the base, and
otherwise what that run's status says. Fails on a status the tick does not
know.
FUN
__scheduler__landing__head_event() {
  if @get __scheduler__landing__head_event__base "$1" '.base' ''; @get __scheduler__landing__head_event__trunk_base "$2" '.trunk.base' ''; [ "$__scheduler__landing__head_event__base" != "$__scheduler__landing__head_event__trunk_base" ]; then
    println "$scheduler__landing__EVENT_OFF_BASE"
    return 0
  fi
  if ! @is_true "$(__scheduler__landing__run_on_head "$1" "$2")"; then
    println "$scheduler__landing__EVENT_UNRUN"
    return 0
  fi

  @get __scheduler__landing__head_event__status "$1" '.run.status' ''
  case "$__scheduler__landing__head_event__status" in
    running) __scheduler__landing__event_running ;;
    success) __scheduler__landing__event_green ;;
    canceled) __scheduler__landing__event_canceled ;;
    *) __scheduler__landing__unknown_status "$__scheduler__landing__head_event__status" ;;
  esac
}

: <<'FUN'
Prints the running event: the head's run on the base is running.
FUN
__scheduler__landing__event_running() {
  println "$scheduler__landing__EVENT_RUNNING"
}

: <<'FUN'
Prints the green event: the head's run on the base succeeded.
FUN
__scheduler__landing__event_green() {
  println "$scheduler__landing__EVENT_GREEN"
}

: <<'FUN'
Prints the canceled event: the head's run on the base was cancelled.
FUN
__scheduler__landing__event_canceled() {
  println "$scheduler__landing__EVENT_CANCELED"
}

: <<'FUN'
Fails naming the run <status> the tick does not know.
FUN
__scheduler__landing__unknown_status() {
  log "scheduler landing: the head's run has a status the tick does not know: $1"
  return 1
}

: <<'FUN'
Prints true when the merge request <mr>'s landing run is on its head and
failed: this head's verdict, not an older head's.
FUN
__scheduler__landing__red_on_head() {
  if ! @is_true "$(__scheduler__landing__has_run "$1")"; then
    @false __scheduler__landing__red_on_head__out
    println "$__scheduler__landing__red_on_head__out"
    return 0
  fi
  if @get __scheduler__landing__red_on_head__sha "$1" '.run.sha' ''; @get __scheduler__landing__red_on_head__head "$1" '.head' ''; [ "$__scheduler__landing__red_on_head__sha" != "$__scheduler__landing__red_on_head__head" ]; then
    @false __scheduler__landing__red_on_head__out
    println "$__scheduler__landing__red_on_head__out"
    return 0
  fi

  @get __scheduler__landing__red_on_head__status "$1" '.run.status' ''
  @succeeds __scheduler__landing__red_on_head__out [ "$__scheduler__landing__red_on_head__status" = failed ]
  println "$__scheduler__landing__red_on_head__out"
}

: <<'FUN'
Prints true when the merge request <mr> has a landing run at all.
FUN
__scheduler__landing__has_run() {
  @get __scheduler__landing__has_run__sha "$1" '.run.sha' ''
  @succeeds __scheduler__landing__has_run__out @defined "$__scheduler__landing__has_run__sha"
  println "$__scheduler__landing__has_run__out"
}

: <<'FUN'
Prints true when the merge request <mr>'s landing run is running.
FUN
__scheduler__landing__running() {
  @get __scheduler__landing__running__status "$1" '.run.status' ''
  @succeeds __scheduler__landing__running__out [ "$__scheduler__landing__running__status" = running ]
  println "$__scheduler__landing__running__out"
}

: <<'FUN'
Prints true when the merge request <mr>'s landing run is the run of its
current head on the trunk's base of <snapshot>, so its verdict will count.
FUN
__scheduler__landing__run_on_head() {
  if @get __scheduler__landing__run_on_head__sha "$1" '.run.sha' ''; @get __scheduler__landing__run_on_head__head "$1" '.head' ''; [ "$__scheduler__landing__run_on_head__sha" != "$__scheduler__landing__run_on_head__head" ]; then
    @false __scheduler__landing__run_on_head__out
    println "$__scheduler__landing__run_on_head__out"
    return 0
  fi

  @get __scheduler__landing__run_on_head__run_base "$1" '.run.base' ''
  @get __scheduler__landing__run_on_head__trunk_base "$2" '.trunk.base' ''
  @succeeds __scheduler__landing__run_on_head__out [ "$__scheduler__landing__run_on_head__run_base" = "$__scheduler__landing__run_on_head__trunk_base" ]
  println "$__scheduler__landing__run_on_head__out"
}

: <<'FUN'
@reduce callback: gives back <acc> with the actions the transitions <table>
give the judged merge request <mr> against <snapshot>: the label when its
state changes, its leaving reported when a state in the queue goes to
reviewing, then the row's actions.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__step() {
  @get __scheduler__landing__step__event "$3" '.event'
  __scheduler__landing__step__row="$(__scheduler__landing__row "$4" "$__scheduler__landing__step__event")"
  @get __scheduler__landing__step__to "$__scheduler__landing__step__row" '.to'

  __scheduler__landing__step__acc="$(__scheduler__landing__label_action "$2" "$3" "$__scheduler__landing__step__to" "$__scheduler__landing__step__event")"
  __scheduler__landing__step__acc="$(__scheduler__landing__leave_action "$__scheduler__landing__step__acc" "$3" "$__scheduler__landing__step__to" "$__scheduler__landing__step__event")"
  @get __scheduler__landing__step__actions "$__scheduler__landing__step__row" '.actions'
  @reduce "$1" __scheduler__landing__perform "$__scheduler__landing__step__actions" "$__scheduler__landing__step__acc" "$3" "$5" "$__scheduler__landing__step__event"
}

: <<'FUN'
Prints the row of <table> for <event>.
FUN
__scheduler__landing__row() {
  @get __scheduler__landing__row__transitions "$1" '.transitions'
  @find __scheduler__landing__row__out __scheduler__landing__row_for "$__scheduler__landing__row__transitions" "$2"
  println "$__scheduler__landing__row__out"
}

: <<'FUN'
@find callback: returns 0 when the row <row> answers <event>.
FUN
__scheduler__landing__row_for() {
  @get __scheduler__landing__row_for__event "$1" '.event' ''
  [ "$__scheduler__landing__row_for__event" = "$2" ]
}

: <<'FUN'
@reduce callback: gives back <acc> with the action a row names as <name> built
for the merge request <mr> against <snapshot>, under the rule <event>. Fails
naming an action no row may name.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__perform() {
  @unwrap __scheduler__landing__perform__name "$3"
  case "$__scheduler__landing__perform__name" in
    "$scheduler__landing__ACTION_CANCEL_STALE_RUN") @copy "$1" "$(__scheduler__landing__cancel_stale_action "$2" "$4" "$5" "$6")" ;;
    "$scheduler__landing__ACTION_CANCEL_RUN") @copy "$1" "$(__scheduler__landing__cancel_action "$2" "$4" "$6")" ;;
    "$scheduler__landing__ACTION_REBASE") @copy "$1" "$(__scheduler__landing__rebase_action "$2" "$4" "$5" "$6")" ;;
    "$scheduler__landing__ACTION_START_RUN") @copy "$1" "$(__scheduler__landing__start_action "$2" "$4" "$6")" ;;
    "$scheduler__landing__ACTION_MERGE") @copy "$1" "$(__scheduler__landing__merge_action "$2" "$4" "$6")" ;;
    *) @copy "$1" "$(__scheduler__landing__unknown_action "$__scheduler__landing__perform__name" "$6")" ;;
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
  @get __scheduler__landing__label_action__from "$2" '.label' ''
  if [ "$__scheduler__landing__label_action__from" = "$3" ]; then
    println "$1"
    return 0
  fi

  @obj __scheduler__landing__label_action__facts '.from' "$__scheduler__landing__label_action__from"
  @get __scheduler__landing__label_action__iid "$2" '.iid'
  __scheduler__landing__label_action__action="$(__scheduler__landing__action "$scheduler__landing__PERFORMS_LABEL" "$__scheduler__landing__label_action__iid" "$4" "$__scheduler__landing__label_action__facts" '.label' "$3")"
  @push __scheduler__landing__label_action__out "$1" "$__scheduler__landing__label_action__action"
  println "$__scheduler__landing__label_action__out"
}

: <<'FUN'
Prints <acc> with a leave action for <mr> when the label it carries had it
in the queue and its state <to> is reviewing, so leaving is reported once,
with <event> as the reason; <acc> unchanged otherwise.
FUN
__scheduler__landing__leave_action() {
  @get __scheduler__landing__leave_action__from "$2" '.label' ''
  if [ "$3" != "$scheduler__landing__STATE_REVIEWING" ]; then
    println "$1"
    return 0
  fi
  if [ "$__scheduler__landing__leave_action__from" != "$scheduler__landing__STATE_WAITING" ] \
    && [ "$__scheduler__landing__leave_action__from" != "$scheduler__landing__STATE_HEAD" ]; then
    println "$1"
    return 0
  fi

  @get __scheduler__landing__leave_action__head "$2" '.head'
  @obj __scheduler__landing__leave_action__facts '.from' "$__scheduler__landing__leave_action__from" '.head' "$__scheduler__landing__leave_action__head"
  @get __scheduler__landing__leave_action__iid "$2" '.iid'
  __scheduler__landing__leave_action__action="$(__scheduler__landing__action "$scheduler__landing__PERFORMS_LEAVE" "$__scheduler__landing__leave_action__iid" "$4" "$__scheduler__landing__leave_action__facts" '.reason' "$4")"
  @push __scheduler__landing__leave_action__out "$1" "$__scheduler__landing__leave_action__action"
  println "$__scheduler__landing__leave_action__out"
}

: <<'FUN'
Prints <acc> with a cancel_run action for the head <mr> when its run is
running and is not the run of its head on the trunk's base of <snapshot>,
under <event>; <acc> unchanged otherwise.
FUN
__scheduler__landing__cancel_stale_action() {
  if ! @is_true "$(__scheduler__landing__running "$2")"; then
    println "$1"
    return 0
  fi
  if @is_true "$(__scheduler__landing__run_on_head "$2" "$3")"; then
    println "$1"
    return 0
  fi

  @get __scheduler__landing__cancel_stale_action__head "$2" '.head'
  @get __scheduler__landing__cancel_stale_action__run_base "$2" '.run.base' ''
  @get __scheduler__landing__cancel_stale_action__trunk_base "$3" '.trunk.base' ''
  @obj __scheduler__landing__cancel_stale_action__facts \
    '.head' "$__scheduler__landing__cancel_stale_action__head" \
    '.run_base' "$__scheduler__landing__cancel_stale_action__run_base" \
    '.trunk_base' "$__scheduler__landing__cancel_stale_action__trunk_base"
  @get __scheduler__landing__cancel_stale_action__iid "$2" '.iid'
  @get __scheduler__landing__cancel_stale_action__sha "$2" '.run.sha'
  __scheduler__landing__cancel_stale_action__action="$(__scheduler__landing__action "$scheduler__landing__PERFORMS_CANCEL_RUN" "$__scheduler__landing__cancel_stale_action__iid" "$4" "$__scheduler__landing__cancel_stale_action__facts" '.run' "$__scheduler__landing__cancel_stale_action__sha")"
  @push __scheduler__landing__cancel_stale_action__out "$1" "$__scheduler__landing__cancel_stale_action__action"
  println "$__scheduler__landing__cancel_stale_action__out"
}

: <<'FUN'
Prints <acc> with a cancel_run action for <mr> under <event> when its run
is running, since a merge request that is not the head has no run to
finish; <acc> unchanged otherwise.
FUN
__scheduler__landing__cancel_action() {
  if ! @is_true "$(__scheduler__landing__running "$2")"; then
    println "$1"
    return 0
  fi

  @get __scheduler__landing__cancel_action__head "$2" '.head'
  @obj __scheduler__landing__cancel_action__facts '.head' "$__scheduler__landing__cancel_action__head"
  @get __scheduler__landing__cancel_action__iid "$2" '.iid'
  @get __scheduler__landing__cancel_action__sha "$2" '.run.sha'
  __scheduler__landing__cancel_action__action="$(__scheduler__landing__action "$scheduler__landing__PERFORMS_CANCEL_RUN" "$__scheduler__landing__cancel_action__iid" "$3" "$__scheduler__landing__cancel_action__facts" '.run' "$__scheduler__landing__cancel_action__sha")"
  @push __scheduler__landing__cancel_action__out "$1" "$__scheduler__landing__cancel_action__action"
  println "$__scheduler__landing__cancel_action__out"
}

: <<'FUN'
Prints <acc> with a rebase action for the head <mr> onto the trunk's base
of <snapshot>, under <event>.
FUN
__scheduler__landing__rebase_action() {
  @get __scheduler__landing__rebase_action__head "$2" '.head'
  @get __scheduler__landing__rebase_action__base "$2" '.base' ''
  @obj __scheduler__landing__rebase_action__facts '.head' "$__scheduler__landing__rebase_action__head" '.base' "$__scheduler__landing__rebase_action__base"
  @get __scheduler__landing__rebase_action__iid "$2" '.iid'
  @get __scheduler__landing__rebase_action__trunk_base "$3" '.trunk.base'
  __scheduler__landing__rebase_action__action="$(__scheduler__landing__action "$scheduler__landing__PERFORMS_REBASE" "$__scheduler__landing__rebase_action__iid" "$4" "$__scheduler__landing__rebase_action__facts" '.onto' "$__scheduler__landing__rebase_action__trunk_base")"
  @push __scheduler__landing__rebase_action__out "$1" "$__scheduler__landing__rebase_action__action"
  println "$__scheduler__landing__rebase_action__out"
}

: <<'FUN'
Prints <acc> with a start_run action for the marked head <mr>, under
<event>.
FUN
__scheduler__landing__start_action() {
  @get __scheduler__landing__start_action__sha "$2" '.run.sha' ''
  @get __scheduler__landing__start_action__status "$2" '.run.status' ''
  @obj __scheduler__landing__start_action__facts '.run' "$__scheduler__landing__start_action__sha" '.status' "$__scheduler__landing__start_action__status"
  @get __scheduler__landing__start_action__iid "$2" '.iid'
  @get __scheduler__landing__start_action__head "$2" '.head'
  __scheduler__landing__start_action__action="$(__scheduler__landing__action "$scheduler__landing__PERFORMS_START_RUN" "$__scheduler__landing__start_action__iid" "$3" "$__scheduler__landing__start_action__facts" '.head' "$__scheduler__landing__start_action__head")"
  @push __scheduler__landing__start_action__out "$1" "$__scheduler__landing__start_action__action"
  println "$__scheduler__landing__start_action__out"
}

: <<'FUN'
Prints <acc> with a merge action for the head <mr> at its head, whose
landing run is green, under <event>.
FUN
__scheduler__landing__merge_action() {
  @get __scheduler__landing__merge_action__sha "$2" '.run.sha'
  @get __scheduler__landing__merge_action__status "$2" '.run.status'
  @obj __scheduler__landing__merge_action__facts '.run' "$__scheduler__landing__merge_action__sha" '.status' "$__scheduler__landing__merge_action__status"
  @get __scheduler__landing__merge_action__iid "$2" '.iid'
  @get __scheduler__landing__merge_action__head "$2" '.head'
  __scheduler__landing__merge_action__action="$(__scheduler__landing__action "$scheduler__landing__PERFORMS_MERGE" "$__scheduler__landing__merge_action__iid" "$3" "$__scheduler__landing__merge_action__facts" '.sha' "$__scheduler__landing__merge_action__head")"
  @push __scheduler__landing__merge_action__out "$1" "$__scheduler__landing__merge_action__action"
  println "$__scheduler__landing__merge_action__out"
}

: <<'FUN'
Prints one action: <action> on the merge request <iid> (null for the
repository), under <rule>, with <facts>, and any path and value pairs that
follow set on it.

  __scheduler__landing__action merge 12 green "$facts" '.sha' h1
  -> {"action":"merge","iid":12,"rule":"green","facts":{...},"sha":"h1"}
FUN
__scheduler__landing__action() {
  @obj __scheduler__landing__action__action '.action' "$1" '.iid' "$2" '.rule' "$3" '.facts' "$4"
  shift 4
  if [ $# -eq 0 ]; then
    println "$__scheduler__landing__action__action"
    return 0
  fi

  @set __scheduler__landing__action__out "$__scheduler__landing__action__action" "$@"
  println "$__scheduler__landing__action__out"
}

: <<'FUN'
Prints the transitions in the yaml file <file> as a struct, validated
against the schema. Fails when the file is missing, is not yaml, or does not
have the shape the schema says.
FUN
__scheduler__landing__load() {
  __scheduler__landing__load__text="$(cat "$1")" || return 1
  @from_yaml __scheduler__landing__load__table "$__scheduler__landing__load__text" || return 1
  @validate "$__scheduler__landing__load__table" "$__scheduler__landing__SCHEMA" || return 1

  println "$__scheduler__landing__load__table"
}

: <<'FUN'
Prints the problems with the transitions <table>, as a struct array of
messages: a discipline the queue kind does not know, an event with no row
or more than one, a row naming an event or a state the queue does not
have. Empty when the table is fit to walk.
FUN
__scheduler__landing__problems() {
  @arr __scheduler__landing__problems__empty
  __scheduler__landing__problems__acc="$(__scheduler__landing__discipline_problem "$__scheduler__landing__problems__empty" "$1")"
  @enum_values __scheduler__landing__problems__events scheduler__landing__EVENT
  @reduce __scheduler__landing__problems__acc __scheduler__landing__event_problem "$__scheduler__landing__problems__events" "$__scheduler__landing__problems__acc" "$1"
  @get __scheduler__landing__problems__transitions "$1" '.transitions'
  @reduce __scheduler__landing__problems__out __scheduler__landing__row_problem "$__scheduler__landing__problems__transitions" "$__scheduler__landing__problems__acc"
  println "$__scheduler__landing__problems__out"
}

: <<'FUN'
Prints <acc> with a problem when the <table>'s discipline is not one the
queue kind loaded.
FUN
__scheduler__landing__discipline_problem() {
  @get __scheduler__landing__discipline_problem__name "$2" '.discipline' ''
  if @any __scheduler__landing__discipline_problem__known __scheduler__landing__is_word "$(queue__names)" "$__scheduler__landing__discipline_problem__name"; @is_true "$__scheduler__landing__discipline_problem__known"; then
    println "$1"
    return 0
  fi

  @wrap __scheduler__landing__discipline_problem__problem "the discipline is not one the queue kind knows: $__scheduler__landing__discipline_problem__name"
  @push __scheduler__landing__discipline_problem__out "$1" "$__scheduler__landing__discipline_problem__problem"
  println "$__scheduler__landing__discipline_problem__out"
}

: <<'FUN'
@any callback: returns 0 when the wrapped <word> is <name>.
FUN
__scheduler__landing__is_word() {
  @unwrap __scheduler__landing__is_word__text "$1"
  [ "$__scheduler__landing__is_word__text" = "$2" ]
}

: <<'FUN'
@reduce callback: gives back <acc> with a problem when the wrapped <event> has
no row in <table>, or more than one.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__event_problem() {
  @unwrap __scheduler__landing__event_problem__event "$3"
  @get __scheduler__landing__event_problem__transitions "$4" '.transitions'
  @reduce __scheduler__landing__event_problem__count __scheduler__landing__count_rows "$__scheduler__landing__event_problem__transitions" 0 "$__scheduler__landing__event_problem__event"
  if [ "$__scheduler__landing__event_problem__count" -eq 1 ]; then
    @copy "$1" "$2"
    return 0
  fi

  @wrap __scheduler__landing__event_problem__problem "the event $__scheduler__landing__event_problem__event has $__scheduler__landing__event_problem__count rows, not one"
  @push "$1" "$2" "$__scheduler__landing__event_problem__problem"
}

: <<'FUN'
@reduce callback: gives back <count> plus one when the row <row> answers
<event>.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__count_rows() {
  @get __scheduler__landing__count_rows__row_event "$3" '.event' ''
  if [ "$__scheduler__landing__count_rows__row_event" = "$4" ]; then
    @copy "$1" "$(( $2 + 1 ))"
    return 0
  fi

  @copy "$1" "$2"
}

: <<'FUN'
@reduce callback: gives back <acc> with a problem for each of the row <row>'s
event and state that the queue does not have.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__row_problem() {
  __scheduler__landing__row_problem__acc="$2"
  @get __scheduler__landing__row_problem__event "$3" '.event' ''
  @get __scheduler__landing__row_problem__to "$3" '.to' ''
  if ! @enum_check __scheduler__landing__row_problem__event_checked scheduler__landing__EVENT "$__scheduler__landing__row_problem__event" >/dev/null 2>&1; then
    @wrap __scheduler__landing__row_problem__event_problem "a row names an event the queue does not judge: $__scheduler__landing__row_problem__event"
    @push __scheduler__landing__row_problem__acc "$__scheduler__landing__row_problem__acc" "$__scheduler__landing__row_problem__event_problem"
  fi
  if ! @enum_check __scheduler__landing__row_problem__to_checked scheduler__landing__STATE "$__scheduler__landing__row_problem__to" >/dev/null 2>&1; then
    @wrap __scheduler__landing__row_problem__state_problem "a row goes to a state the queue does not have: $__scheduler__landing__row_problem__to"
    @push __scheduler__landing__row_problem__acc "$__scheduler__landing__row_problem__acc" "$__scheduler__landing__row_problem__state_problem"
  fi

  @arr __scheduler__landing__row_problem__no_actions
  @get __scheduler__landing__row_problem__actions "$3" '.actions' "$__scheduler__landing__row_problem__no_actions"
  @reduce "$1" __scheduler__landing__action_problem "$__scheduler__landing__row_problem__actions" "$__scheduler__landing__row_problem__acc" "$__scheduler__landing__row_problem__event"
}

: <<'FUN'
@reduce callback: gives back <acc> with a problem when the wrapped action
<name> in the row for <event> is not one the tick can build.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__action_problem() {
  @unwrap __scheduler__landing__action_problem__name "$3"
  if @enum_check __scheduler__landing__action_problem__name_checked scheduler__landing__ACTION "$__scheduler__landing__action_problem__name" >/dev/null 2>&1; then
    @copy "$1" "$2"
    return 0
  fi

  @wrap __scheduler__landing__action_problem__problem "the row for $4 names an action the tick cannot build: $__scheduler__landing__action_problem__name"
  @push "$1" "$2" "$__scheduler__landing__action_problem__problem"
}

: <<'FUN'
@reduce callback: gives back <acc> with a problem when the merge request <mr>
has a landing run in a status the tick does not know.

The result is assigned to the variable that $1 names.
FUN
__scheduler__landing__status_problem() {
  @get __scheduler__landing__status_problem__status "$3" '.run.status' ''
  if ! @is_true "$(__scheduler__landing__has_run "$3")"; then
    @copy "$1" "$2"
    return 0
  fi
  if @enum_check __scheduler__landing__status_problem__status_checked scheduler__landing__STATUS "$__scheduler__landing__status_problem__status" >/dev/null 2>&1; then
    @copy "$1" "$2"
    return 0
  fi

  @get __scheduler__landing__status_problem__iid "$3" '.iid'
  @wrap __scheduler__landing__status_problem__problem "the run of $__scheduler__landing__status_problem__iid has a status the tick does not know: $__scheduler__landing__status_problem__status"
  @push "$1" "$2" "$__scheduler__landing__status_problem__problem"
}

: <<'FUN'
@foreach callback: logs the wrapped problem <message>.
FUN
__scheduler__landing__report() {
  @unwrap __scheduler__landing__report__text "$1"
  log "scheduler landing: $__scheduler__landing__report__text"
}
