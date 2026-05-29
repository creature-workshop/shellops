#!/usr/bin/env bash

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

Design choice (per plan §2 "Forge selector"): a single env var rather
than per-CLI flags. Set SHELLOPS_FORGE once at the top of the pipeline
and every shellops invocation downstream picks the right backend with
zero plumbing.

SHELLOPS_FORGE values:
  - forgejo  (default)
  - gitlab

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

  options="$(jq_set "$(forge_new_release_options)" '.tag_name' "v1.2.3" ...)"
  forge_create_release "$options"
DOC

import "$SHELLOPS_DIR/lib/manifest.api.sh"

:<<'DOC'
Returns the currently selected forge: "gitlab" or "forgejo".

Reads SHELLOPS_FORGE, defaulting to "forgejo" for backward compat. The
value is lowercased so callers can set it loosely (FORGEJO, GitLab, ...).

Usage: forge_selected
DOC
function forge_selected() {
  local raw="${SHELLOPS_FORGE:-forgejo}"
  printf '%s\n' "${raw,,}"
}

:<<'DOC'
Returns 0 if the selected forge equals "$1", 1 otherwise.

Usage:
  if forge_is gitlab; then ... fi
DOC
function forge_is() {
  [[ "$(forge_selected)" == "$1" ]]
}

:<<'DOC'
Returns the canonical name of the env var holding the API admin token
for the selected forge. CLIs use this to print a helpful error when the
token is missing.

Both Forgejo and GitLab consume the same FORGE_ADMIN_TOKEN name -- the
secret value behind it is what differs per environment. Keeping the env
name stable means workflow YAMLs only need to wire FORGE_ADMIN_TOKEN
once regardless of which forge is active.

Usage: forge_token_env_name
DOC
function forge_token_env_name() {
  printf '%s\n' "FORGE_ADMIN_TOKEN"
}

:<<'DOC'
Returns the env var holding the bot token used for PR/MR-context
operations (PR hygiene, plan-version conflict comments). Same name
across both forges for the same reason as forge_token_env_name.

Usage: forge_pr_token_env_name
DOC
function forge_pr_token_env_name() {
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

function forge_api_base()            { "${__forge_api__BACKEND}_api_base" "$@"; }
function forge_create_release()      { "${__forge_api__BACKEND}_create_release" "$@"; }
function forge_upload_artifact()     { "${__forge_api__BACKEND}_upload_artifact" "$@"; }
function forge_get_pull_request()    { "${__forge_api__BACKEND}_get_pull_request" "$@"; }
function forge_create_pull_request() { "${__forge_api__BACKEND}_create_pull_request" "$@"; }
function forge_list_comments()       { "${__forge_api__BACKEND}_list_comments" "$@"; }
function forge_create_comment()      { "${__forge_api__BACKEND}_create_comment" "$@"; }
function forge_list_pr_comments()    { "${__forge_api__BACKEND}_list_pr_comments" "$@"; }
function forge_create_pr_comment()   { "${__forge_api__BACKEND}_create_pr_comment" "$@"; }
function forge_list_labels()         { "${__forge_api__BACKEND}_list_labels" "$@"; }
function forge_create_label()        { "${__forge_api__BACKEND}_create_label" "$@"; }
function forge_edit_label()          { "${__forge_api__BACKEND}_edit_label" "$@"; }
function forge_list_org_repos()      { "${__forge_api__BACKEND}_list_org_repos" "$@"; }
function forge_get_raw_file()        { "${__forge_api__BACKEND}_get_raw_file" "$@"; }
