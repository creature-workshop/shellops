#!/usr/bin/env bash
set -euo pipefail

USAGE="$(cat <<'HELP'
Writes the transcript of one calls file over the forge facade. No forge is
asked anything: the calls read and write page URLs and review states, and
name the repository an adaptor is working in, which need no network. GitLab
is at https://gl.example, Forgejo at https://fj.example, and GitHub's pages
are under github.com. The variables a pipeline sets for its own repository
are unset, so a call sees only what it sets for itself.

A call is a facade or adaptor function and its arguments, run as written in
a shell of its own, with the facade loaded on the forge the last "on" line
named. What the call prints and what it logs are the answer together. The
other verbs are this harness's:

  on <forge>              load the facade on gitlab or forgejo for the calls
                          that follow, or the github adaptor beside the
                          gitlab facade
  round_trip <options>    the URL of the code review the options name, then
                          the code review read back out of that URL
  with NAME=VALUE <call>  the call with that variable exported for it alone
  in <document> <call>    the call with the fileset's document directory as
                          the project, so the manifest there is the one read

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
# shellcheck source=/dev/null
. "$TEST_DIR/helpers/structs.bash"

# VAR: The forge the calls run on: gitlab, forgejo or github. An "on" line sets it.
FORGE=gitlab

main() {
  require_usage "$@"
  forget_pipeline_variables
  golden__transcribe run_call "$1"
}

: <<'FUN'
Unsets the variables a pipeline sets for its own repository, so that a
repository call reads only the variable a "with" line sets for it.
FUN
forget_pipeline_variables() {
  unset CI_PROJECT_PATH GITHUB_REPOSITORY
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
    with) answer_in_facade "$(with_variable_script "$(golden__argument_of "$1")")" ;;
    in) answer_in_facade "$(in_project_script "$(golden__argument_of "$1")")" ;;
    *) answer_in_facade "$1" ;;
  esac
}

: <<'FUN'
Prints the shell that runs a call with one variable set for it: the
NAME=VALUE at the start of the text, exported, then the rest of the text as
the call.

  with_variable_script "CI_PROJECT_PATH=org/tool forge__repository"
    -> export CI_PROJECT_PATH=org/tool; forge__repository
FUN
with_variable_script() {
  printf 'export %s; %s\n' "${1%% *}" "$(golden__argument_of "$1")"
}

: <<'FUN'
Prints the shell that runs a call with a document directory of the fileset
as the project, so the manifest there is the one the call reads: the
document's name at the start of the text, then the call.

  in_project_script "manifest forge__repository"
    -> export PROJ='<calls dir>/manifest'; forge__repository
FUN
in_project_script() {
  printf "export PROJ='%s'; %s\\n" "$(golden__file_of "${1%% *}")" "$(golden__argument_of "$1")"
}

: <<'FUN'
Prints the shell that runs a round trip: the URL of the code review the
options name, printed, then the code review read back out of that URL.
FUN
round_trip_script() {
  # shellcheck disable=SC2016  # the $-expressions are for the eval that runs the call
  printf 'url="$(%s %s)" && println "$url" && document_as_json "$(%s "$url")"\n' \
    "$(url_function)" \
    "$1" \
    "$(from_url_function)"
}

: <<'FUN'
Prints the function that prints the URL of a code review on the current
forge.
FUN
url_function() {
  if [ "$FORGE" = github ]; then
    println github_review_url
  else
    println forge__review_url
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
# shellcheck disable=SC2034  # the driver reads GOLDEN_ANSWER and GOLDEN_STATUS
answer_in_facade() {
  __answer_in_facade__text="$(run_in_facade "$1" 2>&1)" || GOLDEN_STATUS=$?
  GOLDEN_ANSWER="$(document_as_json "$__answer_in_facade__text")"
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
