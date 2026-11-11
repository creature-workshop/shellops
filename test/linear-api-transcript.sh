#!/usr/bin/env bash
set -euo pipefail

USAGE="$(cat <<'HELP'
Writes the transcript of one calls file over the Linear client,
lib/linear/api.sh, with HTTP stubbed: Linear answers each request with the
next document an "answers" line queued, and nothing is sent anywhere.

A call is a client function and its arguments, run as written in a shell of
its own. A line "as <name> <call>" keeps the call's answer in a register, and
a later call reads it with golden__register_of <name>. What the call prints
and what it logs are the answer together. The other verbs are this
harness's:

  answers <document>...  Linear answers the requests that follow with these
                         documents, one each, in order
  sent                   the variables of every request sent so far, one
                         request per line

Usage: bash test/linear-api-transcript.sh <calls>
HELP
)"

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
SHELLOPS_DIR="${SHELLOPS_DIR:-$(cd "$TEST_DIR/.." && pwd)}"
export SHELLOPS_DIR
export PROJ="$SHELLOPS_DIR"

# shellcheck source=/dev/null
. "$SHELLOPS_DIR/.envrc"
# shellcheck source=/dev/null
. "$SHELL_GOLDENS_DIR/shell/golden/api.sh"
# shellcheck source=/dev/null
. "$TEST_DIR/helpers/structs.bash"
import "$SHELLOPS_DIR/lib/linear/api.sh"
# shellcheck source=/dev/null
. "$TEST_DIR/helpers/http_mock.bash"

main() {
  require_usage "$@"
  http_mock_reset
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
Runs one call line: a harness verb, or the client's function as written.
FUN
run_call() {
  case "${1%% *}" in
    answers) queue_answers "$(golden__argument_of "$1")" ;;
    sent) answer_sent ;;
    *) answer_in_client "$1" ;;
  esac
}

: <<'FUN'
Queues the documents named, resolved beside the calls file, as Linear's
answers to the requests that follow, one each in order.
FUN
queue_answers() {
  for __queue_answers__document in $1; do
    http_mock_enqueue_file "$(golden__file_of "$__queue_answers__document")"
  done
}

: <<'FUN'
Answers the variables of every request sent so far, one request per line in
the order they were sent.
FUN
answer_sent() {
  GOLDEN_ANSWER="$(http_mock_body_log | while IFS= read -r __answer_sent__body; do
    json_at "$__answer_sent__body" .variables
  done)"
}

: <<'FUN'
Runs the text as shell in a subshell over the client, and answers what it
printed and logged together. A failure keeps its status for the transcript.
FUN
# shellcheck disable=SC2034  # the driver reads GOLDEN_ANSWER and GOLDEN_STATUS
answer_in_client() {
  __answer_in_client__text="$(run_in_client "$1" 2>&1)" || GOLDEN_STATUS=$?
  GOLDEN_ANSWER="$(document_as_json "$__answer_in_client__text")"
}

: <<'FUN'
Runs the text as shell in a subshell, which has the client loaded and HTTP
stubbed, as this shell does.
FUN
run_in_client() {
  (
    eval "$1"
  )
}

main "$@"
