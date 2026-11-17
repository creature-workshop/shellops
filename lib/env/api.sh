#!/bin/sh
# shellcheck disable=SC2119  # bare @arr/@obj are the structs empty constructors

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Environment preflight API.

Asserts required environment variables before a job spends any work,
naming every missing one instead of failing on the first.
MODULE

: <<'PUB_FUN'
Asserts that every named variable is set and non-empty, reporting each
missing one before failing.

usage: env__require VERCEL_TOKEN VERCEL_ORG_ID
PUB_FUN
env__require() {
  @arr __env__require__names "$@"
  @arr __env__require__empty
  @reduce __env__require__missing __env__collect_missing \
      "$__env__require__names" \
      "$__env__require__empty"

  if @len __env__require__count "$__env__require__missing"; [ "$__env__require__count" -eq 0 ]; then
    return 0
  fi

  @foreach __env__report_missing "$__env__require__missing"
  return 1
}

: <<'FUN'
@reduce callback: appends the variable name to the accumulator when the
environment leaves it unset or empty.

args:
  $1  The variable that receives the result
  $2  The accumulator (array of missing variable names)
  $3  The variable name (wrapped)
FUN
__env__collect_missing() {
  @unwrap __env__collect_missing__name "$3"

  if @defined "$(printenv "$__env__collect_missing__name" || true)"; then
    @copy "$1" "$2"
    return
  fi

  @push "$1" "$2" "$3"
}

__env__report_missing() {
  @unwrap __env__report_missing__text "$1"
  error "$__env__report_missing__text is not set"
}
