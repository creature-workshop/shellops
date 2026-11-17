#!/usr/bin/env bash
set -euo pipefail

USAGE="$(cat <<'HELP'
Writes the transcript of one calls file over lib/linear/reviews.sh on GitLab,
with the forge stubbed: it answers a merge request by its number, 645, 650,
507 and 642 merged, 495 closed, 643 open, and refuses the rest, so no network
is needed. GitLab is at https://gitlab.example.com.

A call is a function of the module and its arguments, run as written in a
shell of its own. A line "as <name> <call>" keeps the call's answer in a
register, and a later call reads it with golden__register_of <name>. What
the call prints and what it logs are the answer together. The other verb is
this harness's:

  attachments_of <document> <n>  the attachments of issue number n, counted
                                 from 0, in a page of issues Linear answered

Usage: bash test/linear-reviews-transcript.sh <calls>
HELP
)"

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
SHELLOPS_DIR="${SHELLOPS_DIR:-$(cd "$TEST_DIR/.." && pwd)}"
export SHELLOPS_DIR
export PROJ="$SHELLOPS_DIR"
export SHELLOPS_FORGE=gitlab
export GITLAB_API_BASE=https://gitlab.example.com

# shellcheck source=/dev/null
. "$SHELLOPS_DIR/.envrc"
# shellcheck source=/dev/null
. "$SHELL_GOLDENS_DIR/shell/golden/api.sh"
# shellcheck source=/dev/null
. "$TEST_DIR/helpers/structs.bash"
import "$SHELLOPS_DIR/lib/linear/reviews.sh"

main() {
  require_usage "$@"
  stub_forge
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
Loads the GitLab adaptor and replaces the one function the module asks the
forge through, so a merge request's state comes from its number alone.
FUN
stub_forge() {
  forge__load_adaptor gitlab
  gitlab_get_review() { answer_review "$1"; }
}

: <<'FUN'
Answers for the forge: a merge request's state by its number, or a refusal
the way the adaptor refuses a merge request it cannot find.
FUN
answer_review() {
  @get __answer_review__review_number "$1" '.review_number'
  case "$__answer_review__review_number" in
    645|650|507|642) @obj __answer_review__out '.state' merged; println "$__answer_review__out" ;;
    495) @obj __answer_review__out '.state' closed; println "$__answer_review__out" ;;
    643) @obj __answer_review__out '.state' opened; println "$__answer_review__out" ;;
    *) error "GitLab merge request not found"; return 1 ;;
  esac
}

: <<'FUN'
Runs one call line: a harness verb, or the module's function as written.
FUN
run_call() {
  case "${1%% *}" in
    attachments_of) answer_attachments "$(golden__argument_of "$1")" ;;
    *) answer_in_module "$1" ;;
  esac
}

: <<'FUN'
Answers the attachments of one issue in a page Linear answered: the document
is resolved beside the calls file, and the number after it counts the issues
from 0.
FUN
answer_attachments() {
  __answer_attachments__page="$(golden__file_of "${1%% *}")"
  __answer_attachments__index="$(golden__argument_of "$1")"
  GOLDEN_ANSWER="$(json_at "$(cat "$__answer_attachments__page")" ".data.issues.nodes[$__answer_attachments__index].attachments.nodes")"
}

: <<'FUN'
Runs the text as shell in a subshell over the module, and answers what it
printed and logged together. A failure keeps its status for the transcript.
FUN
# shellcheck disable=SC2034  # the driver reads GOLDEN_ANSWER and GOLDEN_STATUS
answer_in_module() {
  __answer_in_module__text="$(run_in_module "$1" 2>&1)" || GOLDEN_STATUS=$?
  GOLDEN_ANSWER="$(document_as_json "$__answer_in_module__text")"
}

: <<'FUN'
Runs the text as shell in a subshell, which has the module loaded and the
forge stubbed, as this shell does.
FUN
run_in_module() {
  (
    eval "$1"
  )
}

main "$@"
