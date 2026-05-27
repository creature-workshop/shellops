#!/usr/bin/env bash

:<<'DOC'
Forge selector. Imports exactly one concrete forge API client based on
the SHELLOPS_FORGE env var, so that downstream callers can reference the
shared surface (new_release_options, create_release, upload_artifact,
get_pull_request, etc.) without caring whether the backend is Forgejo or
GitLab.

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

Because Forgejo and GitLab expose identical names (new_release_options,
create_release, list_labels, list_pr_comments, ...), importing both
would cause whichever is sourced last to silently shadow the other.
This file imports exactly one.

To use a specific forge concretely (e.g. in a CLI that supports both
Forgejo and GitHub backends), import that forge's lib directly. To
write a CLI that should work on either Forgejo or GitLab transparently,
import this file and call the bare names.

Usage:
  source "$SHELLOPS_DIR/.envrc"
  import "$SHELLOPS_DIR/lib/forge.api.sh"

  options="$(jq_set "$(new_release_options)" '.tag_name' "v1.2.3" ...)"
  create_release "$options"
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

case "$(forge_selected)" in
  gitlab)
    import "$SHELLOPS_DIR/lib/gitlab/api.sh"
    ;;
  forgejo)
    import "$SHELLOPS_DIR/lib/forgejo.api.sh"
    ;;
  *)
    error "Unknown SHELLOPS_FORGE value: $(forge_selected). Expected 'forgejo' or 'gitlab'."
    return 1
    ;;
esac
