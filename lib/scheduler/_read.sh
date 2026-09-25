#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/releases/record.sh" \
  "$SHELLOPS_DIR/lib/scheduler/_landing.sh"

: <<'FRAGMENT'
The trunk as the tick lands on it, and the marks a merge request carries:
two of the questions one tick's reading of a repository composes into the
snapshot lib/scheduler/api.sh describes.

The trunk is read from the clone the tick keeps beside the forge, since only
git says which commit a head rebases onto, with the forge asked whether the
trunk's own run is still going. The marks are read off the labels the forge
lists: the state the tick rendered and the priority a person set. Nothing
here decides anything; what a tick does about what it read is
scheduler__landing__decide.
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
