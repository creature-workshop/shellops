#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/git/commits.sh" \
  "$SHELLOPS_DIR/lib/git/rebase.sh" \
  "$SHELLOPS_DIR/lib/releases/record.sh" \
  "$SHELLOPS_DIR/lib/scheduler/_landing.sh" \
  "$SHELLOPS_DIR/lib/time/api.sh"

: <<'FRAGMENT'
One tick's reading of a repository: the snapshot lib/scheduler/api.sh
describes, filled from the forge's own answers and from the clone the tick
keeps beside it.

The forge says which merge requests are open and where each head stands,
then of each one whether its approval rules are met and since when, and
which of its pipelines is the landing run. The clone says the rest, because
the forge cannot: where the trunk stands, which commit a head is rebased on,
and whether it rebases at all. Nothing here decides anything; what a tick
does about what it read is scheduler__landing__decide.

A merge request the forge or the clone would not answer for fails the read
rather than being judged on facts the tick does not have, so a queue read in
half never reaches the tick as a whole one.
FRAGMENT

: <<'CONST'
What a person's priority label scores a merge request, against the 0 of one
carrying none, so a label moves it either way (ADR.19@global).
CONST
__scheduler__landing__PRIORITIES="$(@obj \
  '."priority/low"' -1 \
  '."priority/high"' 1 \
  '."priority/urgent"' 2
)"

# CONST: What the marks a merge request carries are read by.
__scheduler__landing__MARKS="$SHELLOPS_DIR/lib/scheduler/marks.jq"

: <<'PUB_FUN'
Prints the snapshot of the repository <options> names, as lib/scheduler/api.sh
says a snapshot carries it. Fetches the remote first, so the clone holds the
trunk and the heads the snapshot speaks of. Fails when the forge or the clone
could not answer, naming each merge request left unread.

  scheduler__landing__read "$(scheduler__landing__options "$token")"
  -> {"now":1790000000,"trunk":{"branch":"main",...},"merge_requests":[...]}

args:
  $1  The options (scheduler__landing__options)
PUB_FUN
scheduler__landing__read() {
  __scheduler__landing__read__branch="$(__scheduler__landing__branch "$1")" || return 1
  git__fetch_prune "$(@get "$1" '.remote' origin)" || return 1

  __scheduler__landing__read__trunk="$(scheduler__landing__trunk "$1" "$__scheduler__landing__read__branch")" || return 1
  __scheduler__landing__read__reviews="$(forge__open_reviews "$1" "$__scheduler__landing__read__branch")" || return 1
  __scheduler__landing__read__entries="$(@map __scheduler__landing__entry "$__scheduler__landing__read__reviews" "$1" "$__scheduler__landing__read__trunk")"
  __scheduler__landing__read__unread="$(@filter "$__scheduler__landing__read__entries" '.unread != null')"
  if ! @is_zero "$(@len "$__scheduler__landing__read__unread")"; then
    @foreach __scheduler__landing__unread_report "$__scheduler__landing__read__unread"
    return 1
  fi

  @obj \
    '.now' "$(time__epoch_seconds)" \
    '.trunk' "$__scheduler__landing__read__trunk" \
    '.merge_requests' "$__scheduler__landing__read__entries"
}

: <<'FUN'
Prints the trunk the tick lands on: the branch <options> names, or the one
the forge calls its default.
FUN
__scheduler__landing__branch() {
  __scheduler__landing__branch__named="$(@get "$1" '.branch' '')"
  if @defined "$__scheduler__landing__branch__named"; then
    printf '%s\n' "$__scheduler__landing__branch__named"
    return 0
  fi

  forge__default_branch "$1"
}

: <<'PUB_FUN'
Prints the trunk as the tick lands on it, the .trunk of a snapshot: <branch>,
the commit the clone's remote holds it at, the commit a head rebases onto,
which is the record's parent when the tip is a record, and whether a release
commit is about to land. Reads the clone as it stands, so a caller fetches
first. Fails when the clone does not hold the branch, or the forge could not
be asked.

  scheduler__landing__trunk "$options" main
  -> {"branch":"main","head":"7d68...","base":"3f1c...","release_pending":false}

args:
  $1  The options (scheduler__landing__options)
  $2  The trunk's branch
PUB_FUN
scheduler__landing__trunk() {
  __scheduler__landing__trunk__ref="$(@get "$1" '.remote' origin)/$2"
  __scheduler__landing__trunk__head="$(git__commit_of "$__scheduler__landing__trunk__ref")" || return 1
  __scheduler__landing__trunk__base="$(releases__record__base_of "$__scheduler__landing__trunk__ref")" || return 1
  __scheduler__landing__trunk__pending="$(__scheduler__landing__release_pending "$1" "$__scheduler__landing__trunk__ref")" || return 1

  @obj \
    '.branch' "$2" \
    '.head' "$__scheduler__landing__trunk__head" \
    '.base' "$__scheduler__landing__trunk__base" \
    '.release_pending' "$__scheduler__landing__trunk__pending"
}

: <<'FUN'
Prints true when a release commit is about to land on the trunk at <ref>, so
the tick leaves the repository alone until it has: the trunk's own run is
still going and has left no record at the tip yet, which is the window the
release job writes that commit in (ADR.3@global). False once the record is
there or the run has finished. Fails when the forge could not be asked.

args:
  $1  The options
  $2  The trunk's ref in the clone
FUN
__scheduler__landing__release_pending() {
  __scheduler__landing__release_pending__record="$(releases__record__at "$2")" || return 1
  if @defined "$__scheduler__landing__release_pending__record"; then
    @false
    return 0
  fi

  __scheduler__landing__release_pending__head="$(git__commit_of "$2")" || return 1
  __scheduler__landing__release_pending__run="$(forge__run_status "$(@set "$1" '.sha' "$__scheduler__landing__release_pending__head")")" || return 1

  @succeeds [ "$(@get "$__scheduler__landing__release_pending__run" '.state' '')" = pending ]
}

: <<'FUN'
@map callback: prints the open merge request <review> as a snapshot entry,
asking the forge its approval and its landing run, and the clone the commit
its head is rebased on, whether it rebases onto the trunk's base, and the
base of that run. Prints an entry carrying .unread instead when either would
not answer, since a callback's failure does not reach the caller of @map.

args:
  $1  The merge request (iid, head, target, labels)
  $2  The options
  $3  The trunk
FUN
__scheduler__landing__entry() {
  __scheduler__landing__entry__iid="$(@get "$1" '.iid')"
  __scheduler__landing__entry__head="$(@get "$1" '.head' '')"
  __scheduler__landing__entry__options="$(@set "$2" '.review_number' "$__scheduler__landing__entry__iid")"

  if ! __scheduler__landing__entry__approval="$(forge__review_approval "$__scheduler__landing__entry__options")"; then
    __scheduler__landing__unread "$__scheduler__landing__entry__iid" 'the forge would not answer its approval'
    return 0
  fi
  if ! __scheduler__landing__entry__run="$(forge__landing_run "$__scheduler__landing__entry__options")"; then
    __scheduler__landing__unread "$__scheduler__landing__entry__iid" 'the forge would not answer its landing run'
    return 0
  fi
  if ! __scheduler__landing__entry__base="$(git__commits__fork_point "$__scheduler__landing__entry__head" "$(@get "$3" '.head')")"; then
    __scheduler__landing__unread "$__scheduler__landing__entry__iid" 'the clone does not hold its head'
    return 0
  fi
  __scheduler__landing__entry__clean="$(git__rebase__clean "$__scheduler__landing__entry__head" "$(@get "$3" '.base')")" || {
    __scheduler__landing__unread "$__scheduler__landing__entry__iid" 'whether its head rebases onto the trunk'
    return 0
  }
  __scheduler__landing__entry__marks="$(scheduler__landing__marks "$(@get "$1" '.labels' "$(@arr)")")" || return 1

  @obj \
    '.iid' "$__scheduler__landing__entry__iid" \
    '.head' "$__scheduler__landing__entry__head" \
    '.target' "$(@get "$1" '.target' '')" \
    '.base' "$__scheduler__landing__entry__base" \
    '.approved' "$(@get "$__scheduler__landing__entry__approval" '.approved' false)" \
    '.approved_at' "$(@get "$__scheduler__landing__entry__approval" '.approved_at' 0)" \
    '.priority' "$(@get "$__scheduler__landing__entry__marks" '.priority' 0)" \
    '.label' "$(@get "$__scheduler__landing__entry__marks" '.label' '')" \
    '.run' "$(__scheduler__landing__run "$__scheduler__landing__entry__run" "$3")" \
    '.rebases_cleanly' "$__scheduler__landing__entry__clean"
}

: <<'FUN'
Prints the landing <run> as the snapshot carries it, with the commit it was
rebased on in place of the forge's own id, and null for a merge request with
no run. A run the clone can no longer reach was rebased on a commit nothing
holds, which reads as no base at all: the trunk's base it is not, which is
what the tick makes of it.

args:
  $1  The run the forge answered with, or null
  $2  The trunk
FUN
__scheduler__landing__run() {
  __scheduler__landing__run__sha="$(@get "$1" '.sha' '')"
  if ! @defined "$__scheduler__landing__run__sha"; then
    @null
    return 0
  fi

  __scheduler__landing__run__base="$(git__commits__fork_point "$__scheduler__landing__run__sha" "$(@get "$2" '.head')")" || __scheduler__landing__run__base=""

  @obj \
    '.sha' "$__scheduler__landing__run__sha" \
    '.base' "$__scheduler__landing__run__base" \
    '.status' "$(@get "$1" '.status' '')"
}

: <<'PUB_FUN'
Prints the marks the labels <labels> carry: .label, the state of the queue
they show, and .priority, the score a person set on the merge request
(lib/scheduler/marks.jq). The state is the tick's own rendering, read only so
a tick that finds it right writes nothing; the priority is a person's mark
that the tick obeys, low, high or urgent against the 0 of none.

  scheduler__landing__marks '["type/fix","priority/urgent","scheduler/next-merge"]'
  -> {"label":"scheduler/next-merge","priority":2}
PUB_FUN
scheduler__landing__marks() {
  __scheduler__landing__marks__read="$(@obj \
    '.labels' "$1" \
    '.states' "$(@enum_values scheduler__landing__STATE)" \
    '.priorities' "$__scheduler__landing__PRIORITIES"
  )"

  @jq "$__scheduler__landing__MARKS" "$__scheduler__landing__marks__read"
}

: <<'FUN'
Prints the entry standing for a merge request <iid> left unread, for
<reason>.
FUN
__scheduler__landing__unread() {
  @obj '.iid' "$1" '.unread' "$2"
}

: <<'FUN'
@foreach callback: says which merge request's <entry> was left unread.
FUN
__scheduler__landing__unread_report() {
  log "scheduler landing: !$(@get "$1" '.iid') could not be read: $(@get "$1" '.unread')"
}
