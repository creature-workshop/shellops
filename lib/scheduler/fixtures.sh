#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
The snapshots a case of the tick logic needs building before it can assert
anything: a forge's trunk and its open merge requests, as
lib/scheduler/api.sh says a snapshot carries them. A fixture is domain
knowledge, so it sits beside the module rather than in whichever suite
needed it first, and outside api.sh so importing the module hands no fixture
to production code.
FRAGMENT

: <<'PUB_FUN'
Builds a snapshot taken at <now> of a forge whose trunk main stands at
<head>, that commit also the base a head rebases onto, no release pending,
and no merge requests. A case adds merge requests with
scheduler__fixture_with.

  scheduler__fixture_snapshot 1790000000 t1
PUB_FUN
scheduler__fixture_snapshot() {
  __scheduler__fixture_snapshot__trunk="$(@obj '.branch' main '.head' "$2" '.base' "$2" '.release_pending' false)"
  @obj '.now' "$1" '.trunk' "$__scheduler__fixture_snapshot__trunk" '.merge_requests' "$(@arr)"
}

: <<'PUB_FUN'
Builds an open merge request <iid> whose head <head> is rebased on <base>,
approved at <approved_at>, targeting main, with no priority, no label, no
landing run, and rebasing cleanly. A case changes a field with @set.

  scheduler__fixture_merge_request 12 h1 t1 1789990000
PUB_FUN
scheduler__fixture_merge_request() {
  @obj \
    '.iid' "$1" \
    '.head' "$2" \
    '.target' main \
    '.base' "$3" \
    '.approved' true \
    '.approved_at' "$4" \
    '.priority' 0 \
    '.label' '' \
    '.run' null \
    '.rebases_cleanly' true
}

: <<'PUB_FUN'
Builds a landing run of the commit <sha> rebased on <base>, in <status>:
running, success, failed or canceled.

  scheduler__fixture_run h1 t1 running
PUB_FUN
scheduler__fixture_run() {
  @obj '.sha' "$1" '.base' "$2" '.status' "$3"
}

: <<'PUB_FUN'
Prints <snapshot> with the merge request <mr> added to its open ones.

  scheduler__fixture_with "$snapshot" "$(scheduler__fixture_merge_request 12 h1 t1 1789990000)"
PUB_FUN
scheduler__fixture_with() {
  __scheduler__fixture_with__requests="$(@push "$(@get "$1" '.merge_requests' "$(@arr)")" "$2")"
  @set "$1" '.merge_requests' "$__scheduler__fixture_with__requests"
}
