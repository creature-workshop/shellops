#!/usr/bin/env bash
set -euo pipefail

USAGE="$(cat <<'HELP'
Writes the transcript of one calls file over the forge facade. No forge is
asked anything: the calls read and write page URLs and review states, which
need no network. GitLab is at https://gl.example, Forgejo at
https://fj.example, and GitHub's pages are under github.com.

A call is a facade or adaptor function and its arguments, run as written in
a shell of its own, with the facade loaded on the forge the last "on" line
named. What the call prints and what it logs are the answer together. The
other verbs are this harness's:

  on <forge>            load the facade on gitlab or forgejo for the calls
                        that follow, or the github adaptor beside the gitlab
                        facade
  round_trip <options>  the page of the code review the options name, then
                        the code review read back out of that page

Usage: bash test/forge-review-links-transcript.sh <calls>
HELP
)"

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
SHELLOPS_DIR="${SHELLOPS_DIR:-$(cd "$TEST_DIR/.." && pwd)}"
export SHELLOPS_DIR
export PROJ="$SHELLOPS_DIR"
export GITLAB_API_BASE=https://gl.example
export FORGEJO_API_BASE=https://fj.example

# shellcheck source=/dev/null
. "$SHELLOPS_DIR/.envrc"
# shellcheck source=/dev/null
. "$SHELL_GOLDENS_DIR/shell/golden/api.sh"

# VAR: The forge the calls run on: gitlab, forgejo or github. An "on" line sets it.
FORGE=gitlab

main() {
  require_usage "$@"
  golden__transcribe run_call "$1"
}

: <<'FUN'
The calls file is required.
FUN
require_usage() {
  case "${1:-}" in
    -h|--help)
      log "$USAGE"
      exit 0
      ;;
    "")
      error "A calls file is required."
      log "$USAGE"
      exit 2
      ;;
  esac
}

: <<'FUN'
Runs one call line: a harness verb, or the function as written.
FUN
run_call() {
  case "${1%% *}" in
    on) FORGE="$(golden__argument_of "$1")" ;;
    round_trip) answer_in_facade "$(round_trip_script "$(golden__argument_of "$1")")" ;;
    *) answer_in_facade "$1" ;;
  esac
}

: <<'FUN'
Prints the shell that runs a round trip: the page of the code review the
options name, printed, then the code review read back out of that page.
FUN
round_trip_script() {
  # shellcheck disable=SC2016  # the $-expressions are for the eval that runs the call
  printf 'page="$(%s %s)" && println "$page" && %s "$page"\n' \
    "$(page_function)" \
    "$1" \
    "$(from_url_function)"
}

: <<'FUN'
Prints the function that names a code review's page on the current forge.
FUN
page_function() {
  if [ "$FORGE" = github ]; then
    println github_review_page
  else
    println forge__review_page
  fi
}

: <<'FUN'
Prints the function that reads a code review out of a page URL on the
current forge.
FUN
from_url_function() {
  if [ "$FORGE" = github ]; then
    println github_review_from_url
  else
    println forge__review_from_url
  fi
}

: <<'FUN'
Runs the text as shell in a subshell that has the facade loaded on the
current forge, and answers what it printed and logged together. A failure
keeps its status for the transcript.
FUN
answer_in_facade() {
  # shellcheck disable=SC2034  # the driver reads GOLDEN_ANSWER and GOLDEN_STATUS
  GOLDEN_ANSWER="$(run_in_facade "$1" 2>&1)" || GOLDEN_STATUS=$?
}

: <<'FUN'
Runs the text as shell in a subshell with the facade loaded.
FUN
run_in_facade() {
  (
    load_facade
    eval "$1"
  )
}

: <<'FUN'
Loads the facade on the current forge, in the current shell. GitHub has no
facade of its own, so its adaptor is loaded beside the GitLab facade and its
functions are called by name.
FUN
load_facade() {
  if [ "$FORGE" = github ]; then
    export SHELLOPS_FORGE=gitlab
  else
    export SHELLOPS_FORGE="$FORGE"
  fi
  import "$SHELLOPS_DIR/lib/forge/api.sh"
  if [ "$FORGE" = github ]; then
    forge__load_adaptor github
  fi
}

main "$@"
