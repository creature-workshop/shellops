#!/usr/bin/env bash
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor
set -euo pipefail

USAGE="$(cat <<'HELP'
Writes the transcript of one calls file over actions/linear/close-merged-issues
with Linear, the forge and the clock stubbed. Linear answers the issue list
from the documents a "board" call named, and its teams from the shared teams
fixture; the forge answers each merge request by its number, 645, 650, 507
and 642 merged, 495 closed, 643 open, and refuses the rest; the date is
2026-10-25, so the transcript is the same on any day.

A call is the action's function and its arguments, run as written in a
shell of its own, so one call's flags and stubs do not reach the next:
main, issue_filter and comment_body. What the call prints and what it logs
are the answer together. The other verbs are this harness's:

  board <document>...        Linear answers the issue list from these documents
  asked                      the merge requests the forge was asked for so far
  written                    the states and comments written to Linear so far
  without <VAR> <call>       the call with the variable unset
  rejecting_the_key <call>   the call with Linear refusing the key
  without_done_state <call>  the call with a team that has no Done state

Usage: bash test/linear-close-merged-issues-transcript.sh <calls>
HELP
)"

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
SHELLOPS_DIR="${SHELLOPS_DIR:-$(cd "$TEST_DIR/.." && pwd)}"
export SHELLOPS_DIR
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY=test-key
export FORGE_ADMIN_TOKEN=test-token
export SHELLOPS_FORGE=gitlab
export GITLAB_API_BASE=https://gitlab.example.com
export CI_PROJECT_PATH=ksoft/shellops

# shellcheck source=/dev/null
. "$SHELLOPS_DIR/.envrc"
# shellcheck source=/dev/null
. "$SHELL_GOLDENS_DIR/shell/golden/api.sh"
# shellcheck source=/dev/null
. "$TEST_DIR/helpers/structs.bash"

# VAR: The documents Linear answers the issue list from, space-separated paths; a board call sets it.
BOARD=""

# VAR: The directory the forge's asked list and Linear's written list live in for one transcript.
WORK=""

main() {
  require_usage "$@"
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  : > "$WORK/asked"
  : > "$WORK/written"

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
Runs one call line: a harness verb, or the action's function as written.
FUN
run_call() {
  case "${1%% *}" in
    board) remember_board "$(golden__argument_of "$1")" ;;
    asked) answer_sorted "$WORK/asked" ;;
    written) answer_file "$WORK/written" ;;
    without) answer_without "$(golden__argument_of "$1")" ;;
    rejecting_the_key) answer_in_action "linear__list_teams() { return 1; }; $(golden__argument_of "$1")" ;;
    without_done_state) answer_in_action "linear__list_teams() { no_done_state; }; $(golden__argument_of "$1")" ;;
    *) answer_in_action "$1" ;;
  esac
}

: <<'FUN'
Keeps the documents named after "board", resolved beside the calls file, as
the pages Linear answers from.
FUN
remember_board() {
  BOARD=""
  for __remember_board__document in $1; do
    BOARD="$BOARD${BOARD:+ }$(golden__file_of "$__remember_board__document")"
  done
  export BOARD
}

: <<'FUN'
Answers the lines of a file, sorted, and empties it, so the next such call
answers only what came after.
FUN
answer_sorted() {
  GOLDEN_ANSWER="$(sort "$1")"
  : > "$1"
}

: <<'FUN'
Answers the lines of a file as written, and empties it.
FUN
answer_file() {
  GOLDEN_ANSWER="$(cat "$1")"
  : > "$1"
}

: <<'FUN'
Answers the call after the variable's name with that variable unset.
FUN
answer_without() {
  answer_in_action "unset ${1%% *}; $(golden__argument_of "$1")"
}

: <<'FUN'
Runs the text as shell over the action in a shell of its own, with the stubs
in place, and answers what it printed and logged together. A failure keeps
its status for the transcript.
FUN
# shellcheck disable=SC2034  # the driver reads GOLDEN_ANSWER and GOLDEN_STATUS
answer_in_action() {
  __answer_in_action__text="$(run_in_action "$1" 2>&1)" || GOLDEN_STATUS=$?
  GOLDEN_ANSWER="$(document_as_json "$__answer_in_action__text")"
}

: <<'FUN'
Runs the text as shell in a subshell that has the action loaded and stubbed.
FUN
run_in_action() {
  (
    load_action
    eval "$1"
  )
}

: <<'FUN'
Loads the action and the GitLab adaptor, then stubs Linear, the forge and the
clock in the current shell.
FUN
load_action() {
  # shellcheck source=/dev/null
  source "$SHELLOPS_DIR/actions/linear/close-merged-issues"
  forge__load_adaptor gitlab

  linear__list_teams() { json_at "$(cat "$TEST_DIR/fixtures/linear/teams.json")" .data.teams.nodes; }
  linear__list_issues() { list_board; }
  gitlab_get_review() { answer_review "$1"; }
  linear__update_issue_state() { printf 'state %s %s\n' "$1" "$2" >> "$WORK/written"; }
  linear__add_comment() { printf 'comment %s %s\n' "$1" "$2" >> "$WORK/written"; }
  date() { printf '2026-10-25\n'; }
}

: <<'FUN'
Prints the issues of the board's documents as one list, and an empty list
when no board was named.
FUN
list_board() {
  if [ -z "$BOARD" ]; then
    @arr __list_board__out
    println "$__list_board__out"
    return 0
  fi

  @arr __list_board__out
  # shellcheck disable=SC2086  # the documents are space-separated paths, split on purpose
  for __list_board__document in $BOARD; do
    @member __list_board__issues "$(cat "$__list_board__document")" .data.issues.nodes
    @concat __list_board__out "$__list_board__out" "$__list_board__issues"
  done
  json_of "$__list_board__out"
}

: <<'FUN'
Answers for the forge: records which merge request was asked for, then its
state by number, or refuses it the way the adaptor refuses a merge request it
cannot find.
FUN
answer_review() {
  @get __answer_review__review_number "$1" '.review_number'
  @get __answer_review__owner "$1" '.owner'
  @get __answer_review__repo "$1" '.repo'
  printf '%s %s/%s\n' "$__answer_review__review_number" "$__answer_review__owner" "$__answer_review__repo" >> "$WORK/asked"
  @get __answer_review__first "$1" '.review_number'
  case "$__answer_review__first" in
    645|650|507|642) @obj __answer_review__out '.state' merged; println "$__answer_review__out" ;;
    495) @obj __answer_review__out '.state' closed; println "$__answer_review__out" ;;
    643) @obj __answer_review__out '.state' opened; println "$__answer_review__out" ;;
    *) error "GitLab merge request not found"; return 1 ;;
  esac
}

: <<'FUN'
Prints the teams as Linear would when the OPS team has no Done state.
FUN
no_done_state() {
  @arr __no_done_state__no_nodes
  @obj __no_done_state__nodes '.nodes' "$__no_done_state__no_nodes"
  @obj __no_done_state__key '.key' OPS '.states' "$__no_done_state__nodes"
  @arr __no_done_state__out "$__no_done_state__key"
  println "$__no_done_state__out"
}

main "$@"
