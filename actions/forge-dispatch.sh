#!/usr/bin/env bash

:<<'DOC'
Forge-agnostic dispatch helpers for actions that span both Forgejo and
GitLab.

The bare-name surface in lib/forge.api.sh covers releases, PR/MR reads,
options factories, and label CRUD. Everything else (issue/MR comments,
org repo listing, raw file fetch, base URL discovery) is forge-prefixed
in lib/{forgejo,gitlab}/api.sh, so callers that want to work against
either backend either need a per-call `case "$(forge_selected)"` switch
or these dispatchers.

Sources lib/forge.api.sh, which transparently imports the backend
selected by SHELLOPS_FORGE (forgejo by default). After sourcing this
file, callers can call the forge_* helpers below without any further
plumbing.

Per the migration plan: lib/gitlab/ is frozen for this phase, so the
GitLab MR-notes path drops down to the REST API directly here rather
than growing a new gitlab_list_mr_comments helper in the lib.

Usage:
  source "$SHELLOPS_DIR/.envrc"
  import "$SHELLOPS_DIR/actions/forge-dispatch.sh"

  options="$(jq_set '{}' '.pr_number' "$pr" '.token' "$token")"
  forge_create_pr_comment "$options" "Hello"
  forge_list_pr_comments  "$options"
DOC

import \
  "$SHELLOPS_DIR/lib/forge.api.sh" \
  "$SHELLOPS_DIR/lib/http.api.sh"

# ── PR/MR comment dispatch ───────────────────────────────────────────

:<<'DOC'
Lists all comments (notes) on a pull request / merge request.

Forgejo treats PRs as issues, so the same endpoint serves both. GitLab
separates them: gitlab_list_comments queries .project.issue.notes and
won't see MR notes. Since we may not modify lib/gitlab/, the GitLab path
hits the REST /merge_requests/:iid/notes endpoint inline.

Accepts either .pr_number or .issue_number; whichever is set is used.

Usage: forge_list_pr_comments "$options"

  options must include .pr_number (or .issue_number) and .token.
  owner/repo fall back to manifest.json on the GitLab path.
DOC
function forge_list_pr_comments() {
  local options="$1"
  options="$(__forge_pr__normalize_options "$options")"

  case "$(forge_selected)" in
    gitlab)
      __forge_pr__list_gitlab_mr_notes "$options"
      ;;
    *)
      forgejo_list_comments "$options"
      ;;
  esac
}

:<<'DOC'
Creates a comment (note) on a pull request / merge request.

Usage: forge_create_pr_comment "$options" "$body"

  options must include .pr_number (or .issue_number) and .token.
  owner/repo fall back to manifest.json on the GitLab path.
DOC
function forge_create_pr_comment() {
  local options="$1" body="$2"
  options="$(__forge_pr__normalize_options "$options")"

  case "$(forge_selected)" in
    gitlab)
      gitlab_create_mr_comment "$options" "$body"
      ;;
    *)
      forgejo_create_comment "$options" "$body"
      ;;
  esac
}

# Mirror .pr_number and .issue_number to a common value, and inject
# owner/repo from manifest.json when missing. Forgejo's *_endpoint
# helpers fall back to manifest internally, but the GitLab client's
# __gitlab_api__project_path does not -- normalising once here keeps
# callers from having to populate owner/repo just to satisfy GitLab.
function __forge_pr__normalize_options() {
  local options="$1"
  local pr_num issue_num chosen owner repo

  pr_num="$(jq_get "$options" '.pr_number' '')"
  issue_num="$(jq_get "$options" '.issue_number' '')"

  chosen="$pr_num"
  [[ -z "$chosen" ]] && chosen="$issue_num"

  owner="$(jq_get "$options" '.owner' '')"
  repo="$(jq_get "$options" '.repo' '')"
  [[ -z "$owner" ]] && owner="$(manifest_get org 2>/dev/null || echo '')"
  [[ -z "$repo" ]]  && repo="$(manifest_get repo 2>/dev/null || echo '')"

  jq_set "$options" \
    '.pr_number'    "$chosen" \
    '.issue_number' "$chosen" \
    '.owner'        "$owner" \
    '.repo'         "$repo"
}

# REST /api/v4/projects/:id/merge_requests/:iid/notes with manual
# pagination. Returns a JSON array of {id, body, author, ...}.
function __forge_pr__list_gitlab_mr_notes() {
  local options="$1"
  local token base owner repo iid endpoint http_opts
  local page=1 limit=100 all="[]"

  token="$(jq_get "$options" '.token')"
  if ! jq_defined "$token"; then
    error "forge_list_pr_comments: no authorization token set"
    return 1
  fi

  # Fall back to manifest.json for owner/repo so callers don't have to
  # populate them explicitly, matching the forgejo_*_endpoint helpers.
  owner="$(jq_get "$options" '.owner' "$(manifest_get org)")"
  repo="$(jq_get "$options" '.repo' "$(manifest_get repo)")"
  iid="$(jq_get "$options" '.pr_number')"

  if [[ -z "$owner" || -z "$repo" ]]; then
    error "forge_list_pr_comments: missing owner or repo"
    return 1
  fi
  if ! jq_defined "$iid"; then
    error "forge_list_pr_comments: missing pr_number (MR iid)"
    return 1
  fi

  base="$(gitlab_api_base)"
  endpoint="${base}/api/v4/projects/${owner}%2F${repo}/merge_requests/${iid}/notes"
  http_opts="$(jq_set '{}' '.auth' "Bearer $token")"

  while true; do
    local result count
    result="$(http_get "${endpoint}?page=${page}&per_page=${limit}" "$http_opts")" || return 1
    count="$(jq_len "$result")"
    all="$(jq_concat "$all" "$result")"

    if (( count < limit )); then
      break
    fi
    (( page++ ))
  done

  echo "$all"
}

# ── Org / raw-file dispatch ──────────────────────────────────────────

:<<'DOC'
Returns the active forge's API/UI base URL (for building clone URLs,
attaching repo links to triage attachments, etc.).

Usage: forge_api_base
DOC
function forge_api_base() {
  case "$(forge_selected)" in
    gitlab) gitlab_api_base ;;
    *)      forgejo_api_base ;;
  esac
}

:<<'DOC'
Lists non-archived repositories/projects in an organization/group.

Both backends already return a Forgejo-shaped list (gitlab_list_org_repos
flattens via flatten_group_projects.jq), so callers can treat the result
identically.

Usage: forge_list_org_repos "$org_options"

  org_options must include .org and .token.
DOC
function forge_list_org_repos() {
  local options="$1"
  case "$(forge_selected)" in
    gitlab) gitlab_list_org_repos "$options" ;;
    *)      forgejo_list_org_repos "$options" ;;
  esac
}

:<<'DOC'
Fetches the raw contents of a file from the default branch (or a given
ref) of a repository/project.

Usage: forge_get_raw_file "$options" "$filepath" [ref]

  options must include .owner, .repo, and .token.
  ref defaults to HEAD/default-branch on each backend.
DOC
function forge_get_raw_file() {
  local options="$1" filepath="$2" ref="${3:-}"
  case "$(forge_selected)" in
    gitlab)
      if [[ -n "$ref" ]]; then
        gitlab_get_raw_file "$options" "$filepath" "$ref"
      else
        gitlab_get_raw_file "$options" "$filepath"
      fi
      ;;
    *)
      # forgejo_get_raw_file ignores ref today; preserved for parity.
      forgejo_get_raw_file "$options" "$filepath"
      ;;
  esac
}
