#!/bin/sh

:<<'DOC'
Forge facade -- the top of the forge "sandwich":

  lib/forge/api.sh        facade  -- forge_* dispatchers + selector (here)
  lib/{forgejo,gitlab}/   adaptor -- <forge>_* implementations
  lib/forge/base.sh       base    -- shared contract + option shapes

Imports the common base plus exactly one concrete adaptor (chosen by
SHELLOPS_FORGE) and exposes a forge-agnostic surface so downstream callers
never name a backend:

  - forge_new_*_options (from the base): release / upload / review /
    label / org option constructors.
  - forge_<op> (defined below): each forwards to <selected>_<op> on the
    active adaptor.
  - composites (defined below, after the dispatchers): assembled from the
    forge_<op> dispatchers rather than forwarded, so each has one definition
    that reads the same on every forge. They live here rather than in a
    caller because "the text of a code review" and "the words a comment's
    author wrote" are forge concepts, wanted by everything that reads
    author-written text.

A single env var rather than per-CLI flags: set SHELLOPS_FORGE once at the
top of the pipeline and every shellops invocation downstream picks the right
backend with zero plumbing.

SHELLOPS_FORGE values:
  - gitlab   (default)
  - forgejo

GitHub is not selected through this dispatcher because:
  1. The publish-release CLI's GitHub path uses different function names
     (new_github_release_options, github_create_release, ...) for
     historical reasons -- they coexist with whichever forge is active.
  2. We only have one consumer of the GitHub client today (cli/publish-release)
     and the existing -g/--github flag covers it. The plan reserves the
     option to extend SHELLOPS_FORGE=github later if more CLIs grow a
     GitHub dependency; that work is out of scope for this phase.

Only one adaptor is imported, so the namespaced <forge>_* functions of the
other backend are simply absent -- there is no name collision to guard
against.

To target one backend concretely (e.g. a CLI that supports both Forgejo
and GitHub), import that adaptor directly and call its <forge>_* functions.
To write a CLI that works on Forgejo or GitLab transparently, import this
file and call the forge_* functions.

Usage:
  source "$SHELLOPS_DIR/.envrc"
  import "$SHELLOPS_DIR/lib/forge/api.sh"

  options="$(@set "$(forge_new_release_options)" '.tag_name' "v1.2.3" ...)"
  forge_create_release "$options"
DOC

import \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/markdown/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

# The backend a run talks to when SHELLOPS_FORGE names none. Named once so the
# fingerprint declaration below reports the default this module actually applies
# rather than a copy of it that can drift.
__forge_api__DEFAULT_FORGE="gitlab"

:<<'DOC'
Returns the currently selected forge: "gitlab" or "forgejo".

Reads SHELLOPS_FORGE, defaulting to "gitlab". The value is lowercased so
callers can set it loosely (FORGEJO, GitLab, ...).

Usage: forge_selected
DOC
forge_selected() {
  printf '%s\n' "${SHELLOPS_FORGE:-$__forge_api__DEFAULT_FORGE}" \
    | tr '[:upper:]' '[:lower:]'
}

:<<'DOC'
Prints the struct boolean for whether the selected forge is <name>.

Usage:
  if @is_true "$(forge_is gitlab)"; then ... fi
DOC
forge_is() {
  @succeeds [ "$(forge_selected)" = "$1" ]
}

:<<'DOC'
Returns the canonical name of the env var holding the API admin token
for the selected forge. CLIs use this to print a helpful error when the
token is missing.

The name (FORGE_ADMIN_TOKEN) is stable regardless of which forge is active
-- only the secret value behind it differs per environment, so workflow
YAMLs wire one name.

Usage: forge_token_env_name
DOC
forge_token_env_name() {
  printf '%s\n' "FORGE_ADMIN_TOKEN"
}

:<<'DOC'
Returns the env var holding the bot token used for code-review-context
operations. The name (FORGE_PR_TOKEN) is stable regardless of which forge
is active; only the secret value differs per environment.

Usage: forge_pr_token_env_name
DOC
forge_pr_token_env_name() {
  printf '%s\n' "FORGE_PR_TOKEN"
}

:<<'DOC'
The API token to authenticate with: FORGE_PR_TOKEN, then FORGE_ADMIN_TOKEN.
Prints nothing when neither is set, leaving the caller to decide whether that
is fatal.

Usage: forge_resolve_token
DOC
forge_resolve_token() {
  if [ -n "${FORGE_PR_TOKEN:-}" ]; then
    printf '%s\n' "$FORGE_PR_TOKEN"
    return 0
  fi

  printf '%s\n' "${FORGE_ADMIN_TOKEN:-}"
}

:<<'DOC'
The API token to authenticate with, failing with the names that would supply one
when there is none. For a caller that cannot do its work unauthenticated.

Usage: forge_require_token
DOC
forge_require_token() {
  __forge_api__require_token__token="$(forge_resolve_token)"
  if [ -z "$__forge_api__require_token__token" ]; then
    error "No forge token. Set $(forge_pr_token_env_name) or $(forge_token_env_name)."
    return 1
  fi

  printf '%s\n' "$__forge_api__require_token__token"
}

# Nothing reaches the forge without these three: which forge is being talked
# to, and the two tokens for talking to it.
fingerprint_input "SHELLOPS_FORGE=$__forge_api__DEFAULT_FORGE"
fingerprint_secret "$(forge_token_env_name)"
fingerprint_secret "$(forge_pr_token_env_name)"

import "$SHELLOPS_DIR/lib/forge/base.sh"

case "$(forge_selected)" in
  gitlab)
    import "$SHELLOPS_DIR/lib/gitlab/api.sh"
    ;;
  forgejo)
    import "$SHELLOPS_DIR/lib/forgejo/api.sh"
    ;;
  *)
    error "Unknown SHELLOPS_FORGE value: $(forge_selected). Expected 'forgejo' or 'gitlab'."
    return 1
    ;;
esac

# forge_<op> forwards to <selected>_<op> on the active adaptor. The backend
# prefix is resolved once here (the selection can't change mid-run), so each
# dispatch is a plain function call rather than a per-call subshell.
__forge_api__BACKEND="$(forge_selected)"

forge_api_base()            { "${__forge_api__BACKEND}_api_base" "$@"; }
forge_create_release()      { "${__forge_api__BACKEND}_create_release" "$@"; }
forge_upload_artifact()     { "${__forge_api__BACKEND}_upload_artifact" "$@"; }
forge_get_review()    { "${__forge_api__BACKEND}_get_review" "$@"; }
forge_create_review() { "${__forge_api__BACKEND}_create_review" "$@"; }
forge_update_review() { "${__forge_api__BACKEND}_update_review" "$@"; }
forge_list_comments()       { "${__forge_api__BACKEND}_list_comments" "$@"; }
forge_create_comment()      { "${__forge_api__BACKEND}_create_comment" "$@"; }
forge_list_review_comments()    { "${__forge_api__BACKEND}_list_review_comments" "$@"; }
forge_create_review_comment()   { "${__forge_api__BACKEND}_create_review_comment" "$@"; }
forge_update_review_comment()   { "${__forge_api__BACKEND}_update_review_comment" "$@"; }
forge_delete_review_comment()   { "${__forge_api__BACKEND}_delete_review_comment" "$@"; }
forge_list_labels()         { "${__forge_api__BACKEND}_list_labels" "$@"; }
forge_create_label()        { "${__forge_api__BACKEND}_create_label" "$@"; }
forge_edit_label()          { "${__forge_api__BACKEND}_edit_label" "$@"; }
forge_list_org_repos()      { "${__forge_api__BACKEND}_list_org_repos" "$@"; }
forge_get_raw_file()        { "${__forge_api__BACKEND}_get_raw_file" "$@"; }

forge_merged_reviews_since() { "${__forge_api__BACKEND}_merged_reviews_since" "$@"; }
forge_default_branch()       { "${__forge_api__BACKEND}_default_branch" "$@"; }
forge_code_review_refs()     { "${__forge_api__BACKEND}_code_review_refs" "$@"; }
# shellcheck disable=SC2120  # forwarded "$@" is the dispatcher shape; forge_review_in_context calls it bare
forge_current_review()       { "${__forge_api__BACKEND}_current_review" "$@"; }
forge_review_labels()        { "${__forge_api__BACKEND}_review_labels" "$@"; }
forge_reconcile_review_labels() { "${__forge_api__BACKEND}_reconcile_review_labels" "$@"; }
forge_comment_is_reply()     { "${__forge_api__BACKEND}_comment_is_reply" "$@"; }
forge_pushed_range()         { "${__forge_api__BACKEND}_pushed_range" "$@"; }
forge_request_review()       { "${__forge_api__BACKEND}_request_review" "$@"; }
forge_reviews_awaiting_author() { "${__forge_api__BACKEND}_reviews_awaiting_author" "$@"; }
forge_mention()              { "${__forge_api__BACKEND}_mention" "$@"; }
forge_review_ref()           { "${__forge_api__BACKEND}_review_ref" "$@"; }

:<<'DOC'
Prints a code review's title and body, one per line.

A review that cannot be read prints nothing rather than failing. A commit can
name a code review that has since been deleted, or one on a host the token
cannot reach, and that is a gap in what is legible rather than a broken run.

Usage: forge_code_review_description "$options" "$number"
DOC
forge_code_review_description() {
  __forge_code_review_description__options="$(@set "$1" '.review_number' "$2")"
  __forge_code_review_description__review="$(
    forge_get_review "$__forge_code_review_description__options" 2>/dev/null
  )" || true

  @defined "$__forge_code_review_description__review" || return 0

  @get "$__forge_code_review_description__review" '.title'
  @get "$__forge_code_review_description__review" '.body'
}

:<<'DOC'
Prints a code review's comments, as a struct array of comment objects.

Whole objects rather than bodies, because a body is not all a reader needs:
forge_comment_authored_body has to ask the backend whether the comment is a
reply, which only the object can answer.

A review that cannot be read prints an empty array, for the reason given in
forge_code_review_description.

Usage: forge_code_review_comments "$options" "$number"
DOC
forge_code_review_comments() {
  __forge_code_review_comments__options="$(@set "$1" '.review_number' "$2")"
  __forge_code_review_comments__comments="$(
    forge_list_review_comments "$__forge_code_review_comments__options" 2>/dev/null
  )" || true

  @defined "$__forge_code_review_comments__comments" || { @arr; return 0; }

  printf '%s\n' "$__forge_code_review_comments__comments"
}

:<<'DOC'
Prints the words a comment's author actually wrote, dropping the quotation a
reply opens with: those are the words of whoever wrote them first, and
crediting them to the replier misleads anything reading a comment for what it
declares.

Whether a comment is a reply is the forge's question; what a quotation looks
like is markdown's, and identical everywhere. Outside a reply the quotation is
deliberate, so it stays.

Usage: forge_comment_authored_body "$comment"
DOC
forge_comment_authored_body() {
  __forge_comment_authored_body__body="$(@get "$1" '.body' '')"

  if [ "$(forge_comment_is_reply "$1")" = true ]; then
    printf '%s\n' "$__forge_comment_authored_body__body" | markdown_strip_leading_quote
    return 0
  fi

  printf '%s\n' "$__forge_comment_authored_body__body"
}

:<<'DOC'
Prints the number of the code review this run is for: the one the environment
already carries, or else the one the forge reports for this pipeline. Nothing
outside a code-review pipeline.

Usage: forge_review_in_context
DOC
forge_review_in_context() {
  __forge_review_in_context__given="${CI_COMMIT_PULL_REQUEST:-}"
  if @defined "$__forge_review_in_context__given"; then
    printf '%s\n' "$__forge_review_in_context__given"
    return 0
  fi

  # shellcheck disable=SC2119  # the dispatcher forwards "$@"; there is nothing to pass
  forge_current_review
}

:<<'DOC'
Prints the token an action comments and labels with: the review bot's, falling
back to the admin token where no bot identity is configured. Nothing when
neither is set.

Usage: forge_comment_token
DOC
forge_comment_token() {
  printf '%s\n' "${FORGE_PR_TOKEN:-${FORGE_ADMIN_TOKEN:-}}"
}

:<<'DOC'
Hands every code review awaiting its author back to the reviewers who asked for
changes, then prints the records it acted on -- shaped as
forge_reviews_awaiting_author returns them -- so a caller can report what
happened without repeating the lookup.

Usage: forge_hand_back_reviews "$review_options"
DOC
forge_hand_back_reviews() {
  __forge_hand_back_reviews__found="$(forge_reviews_awaiting_author "$1")" || return 1

  @foreach __forge_api__hand_back_review "$__forge_hand_back_reviews__found" "$1" || return 1

  printf '%s\n' "$__forge_hand_back_reviews__found"
}

:<<'DOC'
Hands one code review back to each reviewer waiting on it. @foreach hands the
review over as JSON, ready to read.

Usage: __forge_api__hand_back_review "$review" "$options"
DOC
__forge_api__hand_back_review() {
  @foreach __forge_api__request_review_from "$(@get "$1" '.reviewers')" "$1" "$2"
}

:<<'DOC'
Requests review on one code review from one reviewer. @foreach hands the
username over still JSON-encoded, so it is unwrapped before it is used.

Usage: __forge_api__request_review_from '"jerrod"' "$review" "$options"
DOC
__forge_api__request_review_from() {
  __forge_api__request_review_from__options="$(@set "$3" \
    '.review_number' "$(@get "$2" '.iid')" \
    '.reviewer'  "$(@unwrap "$1")"
  )"

  forge_request_review "$__forge_api__request_review_from__options" >/dev/null
}

:<<'DOC'
Prints the forge a run request asks: the one its options name, or the active
one when they name none.

Usage: __forge_api__forge_of "$run_options"
DOC
__forge_api__forge_of() {
  __forge_api__forge_of__named="$(@get "$1" '.forge' '')"
  if @defined "$__forge_api__forge_of__named"; then
    printf '%s\n' "$__forge_api__forge_of__named" | tr '[:upper:]' '[:lower:]'
    return 0
  fi

  forge_selected
}

:<<'DOC'
Makes forge $1's adaptor available for a request that names its forge, which
the active-forge selection above does not cover: a promotion running on one
forge asks the others what they made of the same commit. An adaptor already
loaded is left alone.

Usage: __forge_api__load_adaptor gitlab
DOC
__forge_api__load_adaptor() {
  if command -v "${1}_run_status" >/dev/null 2>&1; then
    return 0
  fi

  case "$1" in
    gitlab|forgejo|github)
      import "$SHELLOPS_DIR/lib/$1/api.sh"
      ;;
    *)
      error "Unknown forge '$1'. Expected 'gitlab', 'forgejo' or 'github'."
      return 1
      ;;
  esac
}

:<<'DOC'
One look at what the forge the options name knows of the commit, as
<forge>_run_status answers it (lib/forge/base.sh).

Usage: forge_run_status "$run_options"
DOC
forge_run_status() {
  __forge_run_status__forge="$(__forge_api__forge_of "$1")"
  __forge_api__load_adaptor "$__forge_run_status__forge" || return 1

  "${__forge_run_status__forge}_run_status" "$1"
}

:<<'DOC'
Prints how many looks a wait of $1 seconds allows at one look every $2
seconds, rounded up and never fewer than one.

  __forge_api__polls 100 15  ->  7
DOC
__forge_api__polls() {
  __forge_api__polls__count=$(( ($1 + $2 - 1) / $2 ))
  if [ "$__forge_api__polls__count" -lt 1 ]; then
    __forge_api__polls__count=1
  fi

  printf '%s\n' "$__forge_api__polls__count"
}

:<<'DOC'
Waits until the forge the options name has finished running the commit .sha,
and prints the outcome as {state, url}: "success", "failure" or "none" when
the forge ran nothing on it. A forge that does not hold the commit yet has
not finished running it, so a mirror's delay is inside the wait like a
queued run is. The wait is bounded by .timeout; running out fails the call
and says how far the forge had got.

Usage: outcome="$(forge_wait_for_run "$run_options")"
DOC
forge_wait_for_run() {
  __forge_wait_for_run__forge="$(__forge_api__forge_of "$1")"
  __forge_api__load_adaptor "$__forge_wait_for_run__forge" || return 1

  __forge_wait_for_run__sha="$(@get "$1" '.sha' '')"
  __forge_wait_for_run__timeout="$(@get "$1" '.timeout' 1800)"
  __forge_wait_for_run__interval="$(@get "$1" '.interval' 15)"
  __forge_wait_for_run__polls="$(__forge_api__polls "$__forge_wait_for_run__timeout" "$__forge_wait_for_run__interval")"
  __forge_wait_for_run__grace="$(__forge_api__polls "$(@get "$1" '.grace' 120)" "$__forge_wait_for_run__interval")"
  __forge_wait_for_run__poll=0
  __forge_wait_for_run__since_carried=0

  while :; do
    __forge_wait_for_run__status="$("${__forge_wait_for_run__forge}_run_status" "$1")" || return 1
    __forge_wait_for_run__poll=$(( __forge_wait_for_run__poll + 1 ))

    if @is_true "$(@get "$__forge_wait_for_run__status" '.carried')"; then
      __forge_wait_for_run__since_carried=$(( __forge_wait_for_run__since_carried + 1 ))
      __forge_wait_for_run__state="$(@get "$__forge_wait_for_run__status" '.state')"
      if @is_true "$(__forge_api__run_settled "$__forge_wait_for_run__state" "$__forge_wait_for_run__since_carried" "$__forge_wait_for_run__grace")"; then
        @obj \
          '.state' "$__forge_wait_for_run__state" \
          '.url'   "$(@get "$__forge_wait_for_run__status" '.url' '')"
        return 0
      fi
    fi

    if [ "$__forge_wait_for_run__poll" -ge "$__forge_wait_for_run__polls" ]; then
      error "Timed out after ${__forge_wait_for_run__timeout}s waiting for $__forge_wait_for_run__forge to finish its run on $__forge_wait_for_run__sha: $(__forge_api__how_far "$__forge_wait_for_run__status")"
      return 1
    fi

    sleep "$__forge_wait_for_run__interval"
  done
}

:<<'DOC'
Prints how far a forge had got with a commit when the wait ran out, from the
last answer $1 its <forge>_run_status gave.

Usage: __forge_api__how_far "$status"
DOC
__forge_api__how_far() {
  if ! @is_true "$(@get "$1" '.carried')"; then
    printf 'it does not hold the commit\n'
    return 0
  fi

  case "$(@get "$1" '.state')" in
    none) printf 'it shows no run\n' ;;
    *)    printf 'its run has not finished\n' ;;
  esac
}

:<<'DOC'
Prints true when a carried commit's run state $1 is the answer, false while
it is still worth another look: a pending run is never settled, a passed or
failed one always is, and no run at all is settled only after $2 looks have
reached the grace of $3, since a forge takes a moment to create a run.

Usage: __forge_api__run_settled "$state" "$looks_since_carried" "$grace_looks"
DOC
__forge_api__run_settled() {
  case "$1" in
    success|failure) @true ;;
    none)            @succeeds [ "$2" -ge "$3" ] ;;
    *)               @false ;;
  esac
}
