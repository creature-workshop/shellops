#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/queue/api.sh"

: <<'FRAGMENT'
The landing queue's tick logic: which open merge requests are in the queue,
which is its head, and what one tick does about each, from a snapshot
alone. lib/scheduler/api.sh says what a snapshot and an action carry.

The rules, in the order they are judged:

  release pending   a release commit is about to land: the repository is
                    skipped and nothing else is decided
  out               a merge request is out of the queue when it is stacked
                    (its target is not the trunk), unapproved on its head,
                    conflicts with the trunk, or its landing run on this
                    head is red
  order             the rest are the queue, ordered by the priority
                    discipline (ADR.19@global); the first is the head
  head              carries next-merge, the landing mark its run's rules
                    read, set before anything else
  waiting           the rest of the queue carry awaiting-merge
  out               carries reviewing, and leaving the queue is reported
                    once, when its label was in the queue

The three labels are the states of a merge request in the queue, one enum
(ADR.2@scheduler), and the four reasons another; an empty reason is a merge
request in the queue. A label is set only when the snapshot's differs, so a
snapshot that already matches the decision yields no actions.
FRAGMENT

# CONST: The discipline the landing queue is ordered by.
__scheduler__landing__QUEUE=priority

@enum scheduler__landing__STATE \
  REVIEWING=scheduler/reviewing \
  WAITING=scheduler/awaiting-merge \
  HEAD=scheduler/next-merge

@enum scheduler__landing__OUT STACK APPROVAL CONFLICT RED

: <<'PUB_FUN'
Prints the actions one tick takes on the landing queue, as a struct array in
the order the adaptor performs them, from <snapshot>. Empty when the forge
already matches the decision.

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

  __scheduler__landing__decide__requests="$(@get "$1" '.merge_requests' "$(@arr)")"
  __scheduler__landing__decide__judged="$(@map __scheduler__landing__judge "$__scheduler__landing__decide__requests" "$1")"
  __scheduler__landing__decide__in="$(@filter "$__scheduler__landing__decide__judged" '.out == ""')"
  __scheduler__landing__decide__out="$(@filter "$__scheduler__landing__decide__judged" '.out != ""')"
  __scheduler__landing__decide__queue="$(queue__order "$__scheduler__landing__QUEUE" "$__scheduler__landing__decide__in")"
  __scheduler__landing__decide__rest="$(@get "$__scheduler__landing__decide__queue" '.[1:]')"

  __scheduler__landing__decide__actions="$(__scheduler__landing__head_actions "$__scheduler__landing__decide__queue" "$1")"
  __scheduler__landing__decide__actions="$(@reduce __scheduler__landing__waiting_actions "$__scheduler__landing__decide__rest" "$__scheduler__landing__decide__actions")"
  @reduce __scheduler__landing__out_actions "$__scheduler__landing__decide__out" "$__scheduler__landing__decide__actions"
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
.out naming why it is out of the queue or empty when it is in, and
.ready_at, when it became ready, for the discipline to order by.
FUN
__scheduler__landing__judge() {
  __scheduler__landing__judge__reason="$(__scheduler__landing__reason "$1" "$2")"
  @set "$1" \
    '.out' "$__scheduler__landing__judge__reason" \
    '.ready_at' "$(@get "$1" '.approved_at' 0)"
}

: <<'FUN'
Prints why the merge request <mr> is out of the queue of <snapshot>, the
first reason that holds of stack, approval, conflict and red, or nothing
when it is in.
FUN
__scheduler__landing__reason() {
  if [ "$(@get "$1" '.target' '')" != "$(@get "$2" '.trunk.branch' '')" ]; then
    printf '%s\n' "$scheduler__landing__OUT_STACK"
    return 0
  fi
  if ! @is_true "$(@get "$1" '.approved' false)"; then
    printf '%s\n' "$scheduler__landing__OUT_APPROVAL"
    return 0
  fi
  if ! @is_true "$(@get "$1" '.rebases_cleanly' false)"; then
    printf '%s\n' "$scheduler__landing__OUT_CONFLICT"
    return 0
  fi
  if @is_true "$(__scheduler__landing__red_on_head "$1")"; then
    printf '%s\n' "$scheduler__landing__OUT_RED"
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
Prints the head's actions from the ordered <queue> and <snapshot>: its
mark. Empty when the queue is.
FUN
__scheduler__landing__head_actions() {
  __scheduler__landing__head_actions__head="$(@get "$1" '.[0]')"
  if ! @defined "$__scheduler__landing__head_actions__head"; then
    @arr
    return 0
  fi

  __scheduler__landing__label_action "$(@arr)" "$__scheduler__landing__head_actions__head" "$scheduler__landing__STATE_HEAD" head
}

: <<'FUN'
@reduce callback: prints <acc> with the actions for a merge request <mr> in
the queue behind the head: awaiting-merge.
FUN
__scheduler__landing__waiting_actions() {
  __scheduler__landing__label_action "$1" "$2" "$scheduler__landing__STATE_WAITING" waiting
}

: <<'FUN'
@reduce callback: prints <acc> with the actions for a merge request <mr> out
of the queue: reviewing, and its leaving reported when its label had it in
the queue.
FUN
__scheduler__landing__out_actions() {
  __scheduler__landing__out_actions__acc="$(__scheduler__landing__label_action "$1" "$2" "$scheduler__landing__STATE_REVIEWING" out)"
  __scheduler__landing__leave_action "$__scheduler__landing__out_actions__acc" "$2"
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
Prints <acc> with a leave action for the judged <mr> when the label it
carries had it in the queue, so leaving is reported once; <acc> unchanged
when it was already out.
FUN
__scheduler__landing__leave_action() {
  __scheduler__landing__leave_action__from="$(@get "$2" '.label' '')"
  if [ "$__scheduler__landing__leave_action__from" != "$scheduler__landing__STATE_WAITING" ] \
    && [ "$__scheduler__landing__leave_action__from" != "$scheduler__landing__STATE_HEAD" ]; then
    printf '%s\n' "$1"
    return 0
  fi

  __scheduler__landing__leave_action__facts="$(@obj '.from' "$__scheduler__landing__leave_action__from" '.head' "$(@get "$2" '.head')")"
  __scheduler__landing__leave_action__action="$(__scheduler__landing__action leave "$(@get "$2" '.iid')" leave "$__scheduler__landing__leave_action__facts" '.reason' "$(@get "$2" '.out')")"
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
