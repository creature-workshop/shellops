#!/bin/sh

:<<'DOC'
Forge facade -- the top of the forge "sandwich":

  lib/forge/api.sh        facade  -- forge_* dispatchers + selector (here)
  lib/{forgejo,gitlab}/   adaptor -- <forge>_* implementations
  lib/forge/base.sh       base    -- shared contract + option shapes

Imports the common base plus exactly one concrete adaptor (chosen by
SHELLOPS_FORGE) and exposes a forge-agnostic surface so downstream callers
never name a backend:

  - forge_new_*_options (from the base): release / upload / pull-request /
    label / org option constructors.
  - forge_<op> (defined below): each forwards to <selected>_<op> on the
    active adaptor.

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
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/markdown/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Returns the currently selected forge: "gitlab" or "forgejo".

Reads SHELLOPS_FORGE, defaulting to "gitlab". The value is lowercased so
callers can set it loosely (FORGEJO, GitLab, ...).

Usage: forge_selected
DOC
forge_selected() {
  printf '%s\n' "${SHELLOPS_FORGE:-gitlab}" | tr '[:upper:]' '[:lower:]'
}

:<<'DOC'
Returns 0 if the selected forge equals "$1", 1 otherwise.

Usage:
  if forge_is gitlab; then ... fi
DOC
forge_is() {
  [ "$(forge_selected)" = "$1" ]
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

# ── Import the active backend ────────────────────────────────────────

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

# ── Operation dispatchers ────────────────────────────────────────────
#
# forge_<op> forwards to <selected>_<op> on the active adaptor. The backend
# prefix is resolved once here (the selection can't change mid-run), so each
# dispatch is a plain function call rather than a per-call subshell.

__forge_api__BACKEND="$(forge_selected)"

forge_api_base()            { "${__forge_api__BACKEND}_api_base" "$@"; }
forge_create_release()      { "${__forge_api__BACKEND}_create_release" "$@"; }
forge_upload_artifact()     { "${__forge_api__BACKEND}_upload_artifact" "$@"; }
forge_get_pull_request()    { "${__forge_api__BACKEND}_get_pull_request" "$@"; }
forge_create_pull_request() { "${__forge_api__BACKEND}_create_pull_request" "$@"; }
forge_update_pull_request() { "${__forge_api__BACKEND}_update_pull_request" "$@"; }
forge_list_comments()       { "${__forge_api__BACKEND}_list_comments" "$@"; }
forge_create_comment()      { "${__forge_api__BACKEND}_create_comment" "$@"; }
forge_list_pr_comments()    { "${__forge_api__BACKEND}_list_pr_comments" "$@"; }
forge_create_pr_comment()   { "${__forge_api__BACKEND}_create_pr_comment" "$@"; }
forge_update_pr_comment()   { "${__forge_api__BACKEND}_update_pr_comment" "$@"; }
forge_delete_pr_comment()   { "${__forge_api__BACKEND}_delete_pr_comment" "$@"; }
forge_list_labels()         { "${__forge_api__BACKEND}_list_labels" "$@"; }
forge_create_label()        { "${__forge_api__BACKEND}_create_label" "$@"; }
forge_edit_label()          { "${__forge_api__BACKEND}_edit_label" "$@"; }
forge_list_org_repos()      { "${__forge_api__BACKEND}_list_org_repos" "$@"; }
forge_get_raw_file()        { "${__forge_api__BACKEND}_get_raw_file" "$@"; }

forge_merged_reviews_since() { "${__forge_api__BACKEND}_merged_reviews_since" "$@"; }
forge_default_branch()       { "${__forge_api__BACKEND}_default_branch" "$@"; }
forge_code_review_refs()     { "${__forge_api__BACKEND}_code_review_refs" "$@"; }
forge_current_review()       { "${__forge_api__BACKEND}_current_review" "$@"; }
forge_review_labels()        { "${__forge_api__BACKEND}_review_labels" "$@"; }
forge_comment_is_reply()     { "${__forge_api__BACKEND}_comment_is_reply" "$@"; }
forge_pushed_range()         { "${__forge_api__BACKEND}_pushed_range" "$@"; }

# ── Composites ───────────────────────────────────────────────────────
#
# Assembled from the dispatchers above rather than forwarded to a backend, so
# there is one definition of each and it reads the same on every forge. They
# belong here rather than in a caller because "the text of a code review" and
# "the words a comment's author wrote" are forge concepts, wanted by everything
# that reads author-written text.

:<<'DOC'
Prints a code review's title and body, one per line.

A review that cannot be read prints nothing rather than failing. A commit can
name a code review that has since been deleted, or one on a host the token
cannot reach, and that is a gap in what is legible rather than a broken run.

Usage: forge_code_review_description "$options" "$number"
DOC
forge_code_review_description() {
  __forge_code_review_description__options="$(@set "$1" '.pr_number' "$2")"
  __forge_code_review_description__review="$(
    forge_get_pull_request "$__forge_code_review_description__options" 2>/dev/null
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
  __forge_code_review_comments__options="$(@set "$1" '.pr_number' "$2")"
  __forge_code_review_comments__comments="$(
    forge_list_pr_comments "$__forge_code_review_comments__options" 2>/dev/null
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
