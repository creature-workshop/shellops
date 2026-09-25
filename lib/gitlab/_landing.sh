#!/bin/sh

: <<'FRAGMENT'
What the landing queue's tick reads from GitLab: the open merge requests
targeting a branch, and whether one's approval rules are met and since when.

Each is one question asked of the forge, answered as the forge states it. The
approval is the rules' own verdict, never a count of names (ADR.6@global).
What the tick makes of the answers, which merge requests are in the queue and
which is its head, is the tick's (lib/scheduler/api.sh), and nothing here
reads a label to decide anything.
FRAGMENT

: <<'FUN'
Prints the open merge requests targeting <branch>, every page read: each as
.iid, .head, .target and .labels as the merge request carries them. Fails
when the forge could not be asked.

  __gitlab__landing__open_reviews "$options" main
  -> [{"iid":555,"head":"b3d27cf9","target":"main","labels":["type/feature"]}]

args:
  $1  Forge options (.token; .owner and .repo optional)
  $2  The branch the merge requests target
FUN
__gitlab__landing__open_reviews() {
  __gitlab__landing__open_reviews__endpoint="$(__gitlab__rest_url "$1" "$__gitlab__MERGE_REQUESTS_ENDPOINT")" || return 1
  __gitlab__landing__open_reviews__http_opts="$(__gitlab__landing__http_opts "$1")" || return 1
  __gitlab__landing__open_reviews__query="$(http__query_string "$(@obj '.state' opened '.target_branch' "$2")")"
  __gitlab__landing__open_reviews__open="$(__gitlab__rest_paginate \
    "$__gitlab__landing__open_reviews__endpoint" \
    "$__gitlab__landing__open_reviews__http_opts" \
    100 \
    "$__gitlab__landing__open_reviews__query"
  )" || return 1

  @jq "$__gitlab__GRAPHQL_DIR/open_reviews.jq" "$__gitlab__landing__open_reviews__open"
}

: <<'FUN'
Prints whether the merge request's approval rules are met and when it became
ready, as the seconds the queue orders by; the readiness is 0 for a merge
request nobody has approved. Fails when the forge could not be asked.

  __gitlab__landing__approval "$options"  ->  {"approved":true,"approved_at":1790292997}

args:
  $1  Forge options (.review_number, .token)
FUN
__gitlab__landing__approval() {
  __gitlab__landing__approval__payload="$(__gitlab__landing__get "$1" "$__gitlab__MERGE_REQUEST_APPROVALS_ENDPOINT")" || return 1
  __gitlab__landing__approval__read="$(@jq "$__gitlab__GRAPHQL_DIR/approval.jq" "$__gitlab__landing__approval__payload")" || return 1
  __gitlab__landing__approval__at="$(@get "$__gitlab__landing__approval__read" '.approved_at' '')"

  if ! @defined "$__gitlab__landing__approval__at"; then
    @set "$__gitlab__landing__approval__read" '.approved_at' 0
    return 0
  fi

  @set "$__gitlab__landing__approval__read" '.approved_at' "$(time__epoch_of "$__gitlab__landing__approval__at")"
}

: <<'FUN'
Prints the REST URL of <endpoint> for the merge request the options name.
Fails when the options name no merge request, or the project cannot be
resolved.
FUN
__gitlab__landing__endpoint() {
  if ! @defined "$(@get "$1" '.review_number' '')"; then
    error "gitlab landing: missing review_number (MR iid)"
    return 1
  fi

  __gitlab__rest_url "$1" "$2"
}

: <<'FUN'
Prints the authorization the options' token carries. Fails when they carry
none.
FUN
__gitlab__landing__http_opts() {
  __gitlab__landing__http_opts__token="$(__gitlab__validate_token "$1")" || return 1

  __gitlab__http_opts "$__gitlab__landing__http_opts__token"
}

: <<'FUN'
Prints what the merge request's <endpoint> answers. Fails when the forge
could not be asked.
FUN
__gitlab__landing__get() {
  __gitlab__landing__get__endpoint="$(__gitlab__landing__endpoint "$1" "$2")" || return 1
  __gitlab__landing__get__http_opts="$(__gitlab__landing__http_opts "$1")" || return 1

  http__get "$__gitlab__landing__get__endpoint" "$__gitlab__landing__get__http_opts"
}
