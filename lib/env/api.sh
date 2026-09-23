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
  __env__require__missing="$(
    @reduce __env__collect_missing \
      "$(@arr "$@")" \
      "$(@arr)"
  )"

  if [ "$(@len "$__env__require__missing")" -eq 0 ]; then
    return 0
  fi

  @foreach __env__report_missing "$__env__require__missing"
  return 1
}

: <<'FUN'
@reduce callback: appends the variable name to the accumulator when the
environment leaves it unset or empty.

args:
  $1  The accumulator (array of missing variable names)
  $2  The variable name (wrapped)
FUN
__env__collect_missing() {
  __env__collect_missing__name="$(@unwrap "$2")"

  if @defined "$(printenv "$__env__collect_missing__name" || true)"; then
    printf '%s\n' "$1"
    return
  fi

  @push "$1" "$2"
}

__env__report_missing() {
  error "$(@unwrap "$1") is not set"
}
