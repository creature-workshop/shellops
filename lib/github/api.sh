#!/bin/sh

:<<'DOC'
GitHub API client for releases.
Mirrors the interface of the Forgejo backend (lib/forgejo/api.sh) but
targets api.github.com.
DOC

import "$SHELLOPS_DIR/lib/manifest/api.sh"
import "$SHELLOPS_DIR/lib/http/api.sh"
import "$SHELLOPS_DIR/lib/string/api.sh"
import "$SHELLOPS_DIR/lib/github/review_merge_command.sh"
import "$SHELLOPS_DIR/lib/forge/base.sh"

__github_api__BASE="https://api.github.com"
__github_api__UPLOAD_BASE="https://uploads.github.com"
__github_api__RELEASE_ENDPOINT="/repos/:owner:/:repo:/releases"
__github_api__UPLOAD_ENDPOINT="/repos/:owner:/:repo:/releases/:release_id:/assets?name=:filename:"
__github_api__DISPATCH_ENDPOINT="/repos/:owner:/:repo:/actions/workflows/:workflow:/dispatches"
__github_api__WORKFLOW_RUNS_ENDPOINT="/repos/:owner:/:repo:/actions/workflows/:workflow:/runs"
__github_api__RUN_ENDPOINT="/repos/:owner:/:repo:/actions/runs/:run_id:"
__github_api__TAG_REF_ENDPOINT="/repos/:owner:/:repo:/git/ref/tags/:tag:"
# Every Actions job on a commit is a check run on it, so one page answers for
# the whole set; a commit GitHub does not hold is a 422 here.
__github_api__CHECK_RUNS_ENDPOINT="/repos/:owner:/:repo:/commits/:sha:/check-runs?per_page=100"
__github_api__JQ_DIR="$SHELLOPS_DIR/lib/github"

__github_api__NL="
"

:<<'DOC'
The GitHub API base URL, the mark that this adaptor is in the process.

Usage: github_api_base
DOC
github_api_base() {
  printf '%s\n' "$__github_api__BASE"
}

__github_api__validate_token() {
  __github_api__validate_token__token="$(@get "$1" '.token')"
  if ! @defined "$__github_api__validate_token__token"; then
    error "No authorization token set"
    return 1
  fi

  echo "$__github_api__validate_token__token"
}

__github_api__http_opts() {
  @obj '.auth' "Bearer $1" '.accept' "application/vnd.github+json"
}

new_github_release_options() {
  @obj \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.tag_name'   "" \
    '.name'       "" \
    '.body'       "" \
    '.prerelease' false \
    '.token'      ""
}

new_github_upload_options() {
  @obj \
    '.owner'        "$(manifest_get org)" \
    '.repo'         "$(manifest_get repo)" \
    '.release_id'   "" \
    '.filename'     "" \
    '.filepath'     "" \
    '.token'        ""
}

# Substitutes one :marker: in an endpoint template with the value read from
# the options object at the same key.
__github_api__fill() {
  string_replace "$1" ":$2:" "$(@get "$3" ".$2")"
}

__github_api__release_endpoint() {
  __github_api__release_endpoint__endpoint="${__github_api__BASE}${__github_api__RELEASE_ENDPOINT}"
  __github_api__release_endpoint__endpoint="$(__github_api__fill "$__github_api__release_endpoint__endpoint" owner "$1")"
  __github_api__fill "$__github_api__release_endpoint__endpoint" repo "$1"
}

__github_api__upload_endpoint() {
  __github_api__upload_endpoint__endpoint="${__github_api__UPLOAD_BASE}${__github_api__UPLOAD_ENDPOINT}"
  __github_api__upload_endpoint__endpoint="$(__github_api__fill "$__github_api__upload_endpoint__endpoint" owner "$1")"
  __github_api__upload_endpoint__endpoint="$(__github_api__fill "$__github_api__upload_endpoint__endpoint" repo "$1")"
  __github_api__upload_endpoint__endpoint="$(__github_api__fill "$__github_api__upload_endpoint__endpoint" release_id "$1")"
  __github_api__fill "$__github_api__upload_endpoint__endpoint" filename "$1"
}

__github_api__release_body() {
  @dump "$1" "{tag_name,name,body,prerelease}"
}

:<<'DOC'
Creates a release via the GitHub API.

Usage: github_create_release "$release_options"
DOC
github_create_release() {
  __github_create_release__token="$(__github_api__validate_token "$1")" || return 1
  __github_create_release__http_opts="$(__github_api__http_opts "$__github_create_release__token")"
  __github_create_release__endpoint="$(__github_api__release_endpoint "$1")"
  __github_create_release__body="$(__github_api__release_body "$1")"

  http_post "$__github_create_release__endpoint" "$__github_create_release__body" "$__github_create_release__http_opts"
}

:<<'DOC'
Uploads a file as a release asset on GitHub.

Usage: github_upload_artifact "$upload_options"
DOC
github_upload_artifact() {
  __github_upload_artifact__filepath="$(@get "$1" '.filepath')"
  __github_upload_artifact__filename="$(@get "$1" '.filename')"
  __github_upload_artifact__token="$(__github_api__validate_token "$1")" || return 1

  if ! @defined "$__github_upload_artifact__filepath" \
    || ! @defined "$__github_upload_artifact__filename"; then
    error "Incomplete file upload information. name: '$__github_upload_artifact__filename', path: '$__github_upload_artifact__filepath'"
    return 1
  fi

  __github_upload_artifact__endpoint="$(__github_api__upload_endpoint "$1")"
  __github_upload_artifact__http_opts="$(__github_api__http_opts "$__github_upload_artifact__token")"
  __github_upload_artifact__http_opts="$(@set "$__github_upload_artifact__http_opts" '.upload_mode' 'binary')"

  http_upload "$__github_upload_artifact__endpoint" "$__github_upload_artifact__filepath" "$__github_upload_artifact__http_opts"
}

new_github_dispatch_options() {
  @obj \
    '.owner'    "$(manifest_get org)" \
    '.repo'     "$(manifest_get repo)" \
    '.workflow' "" \
    '.ref'      "" \
    '.token'    ""
}

__github_api__dispatch_endpoint() {
  __github_api__dispatch_endpoint__endpoint="${__github_api__BASE}${__github_api__DISPATCH_ENDPOINT}"
  __github_api__dispatch_endpoint__endpoint="$(__github_api__fill "$__github_api__dispatch_endpoint__endpoint" owner "$1")"
  __github_api__dispatch_endpoint__endpoint="$(__github_api__fill "$__github_api__dispatch_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__dispatch_endpoint__endpoint" workflow "$1"
}

:<<'DOC'
Dispatches a GitHub Actions workflow on a given ref.

Usage: github_dispatch_workflow "$dispatch_options"
DOC
github_dispatch_workflow() {
  __github_dispatch_workflow__token="$(__github_api__validate_token "$1")" || return 1
  __github_dispatch_workflow__http_opts="$(__github_api__http_opts "$__github_dispatch_workflow__token")"
  __github_dispatch_workflow__ref="$(@get "$1" '.ref')"
  __github_dispatch_workflow__endpoint="$(__github_api__dispatch_endpoint "$1")"
  __github_dispatch_workflow__body="$(@obj '.ref' "$__github_dispatch_workflow__ref")"

  http_post "$__github_dispatch_workflow__endpoint" "$__github_dispatch_workflow__body" "$__github_dispatch_workflow__http_opts"
}

new_github_run_options() {
  @obj \
    '.owner'  "$(manifest_get org)" \
    '.repo'   "$(manifest_get repo)" \
    '.run_id' "" \
    '.token'  ""
}

:<<'DOC'
Lists workflow runs, optionally filtered by branch/ref and event type.
Returns the raw JSON response from the GitHub API.

Usage: github_list_workflow_runs "$dispatch_options"
DOC
github_list_workflow_runs() {
  __github_list_workflow_runs__token="$(__github_api__validate_token "$1")" || return 1
  __github_list_workflow_runs__http_opts="$(__github_api__http_opts "$__github_list_workflow_runs__token")"

  __github_list_workflow_runs__endpoint="${__github_api__BASE}${__github_api__WORKFLOW_RUNS_ENDPOINT}"
  __github_list_workflow_runs__endpoint="$(__github_api__fill "$__github_list_workflow_runs__endpoint" owner "$1")"
  __github_list_workflow_runs__endpoint="$(__github_api__fill "$__github_list_workflow_runs__endpoint" repo "$1")"
  __github_list_workflow_runs__endpoint="$(__github_api__fill "$__github_list_workflow_runs__endpoint" workflow "$1")"

  __github_list_workflow_runs__ref="$(@get "$1" '.ref')"
  if @defined "$__github_list_workflow_runs__ref"; then
    __github_list_workflow_runs__endpoint="${__github_list_workflow_runs__endpoint}?branch=${__github_list_workflow_runs__ref}&per_page=10"
  else
    __github_list_workflow_runs__endpoint="${__github_list_workflow_runs__endpoint}?per_page=10"
  fi

  http_get "$__github_list_workflow_runs__endpoint" "$__github_list_workflow_runs__http_opts"
}

:<<'DOC'
Waits for a dispatched workflow to be picked up as a run.
Returns the run JSON once it appears, or returns 1 on timeout.

Expects dispatch_options with owner, repo, workflow, ref, token.
Optional second argument: max attempts (default 10).
Optional third argument: interval in seconds (default 5).

Usage: github_wait_for_run_start "$dispatch_options" [attempts] [interval]
DOC
github_wait_for_run_start() {
  __github_wait_for_run_start__options="$1"
  __github_wait_for_run_start__max_attempts="${2:-10}"
  __github_wait_for_run_start__interval="${3:-5}"

  __github_wait_for_run_start__attempt=1
  while [ "$__github_wait_for_run_start__attempt" -le "$__github_wait_for_run_start__max_attempts" ]; do
    __github_wait_for_run_start__runs_json="$(github_list_workflow_runs "$__github_wait_for_run_start__options")"
    __github_wait_for_run_start__run_id="$(@get "$__github_wait_for_run_start__runs_json" '.workflow_runs[0].id' "")"

    if @defined "$__github_wait_for_run_start__run_id"; then
      @get "$__github_wait_for_run_start__runs_json" '.workflow_runs[0]'
      return 0
    fi

    sleep "$__github_wait_for_run_start__interval"
    __github_wait_for_run_start__attempt=$((__github_wait_for_run_start__attempt + 1))
  done

  return 1
}

__github_api__run_endpoint() {
  __github_api__run_endpoint__endpoint="${__github_api__BASE}${__github_api__RUN_ENDPOINT}"
  __github_api__run_endpoint__endpoint="$(__github_api__fill "$__github_api__run_endpoint__endpoint" owner "$1")"
  __github_api__run_endpoint__endpoint="$(__github_api__fill "$__github_api__run_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__run_endpoint__endpoint" run_id "$1"
}

:<<'DOC'
Gets a single workflow run by ID.

Usage: github_get_run "$run_options"
DOC
github_get_run() {
  __github_get_run__token="$(__github_api__validate_token "$1")" || return 1
  __github_get_run__http_opts="$(__github_api__http_opts "$__github_get_run__token")"
  __github_get_run__endpoint="$(__github_api__run_endpoint "$1")"

  http_get "$__github_get_run__endpoint" "$__github_get_run__http_opts"
}

:<<'DOC'
Re-runs a workflow run. Returns 0 on success, 1 on failure.

Usage: github_rerun_workflow "$run_options"
DOC
github_rerun_workflow() {
  __github_rerun_workflow__token="$(__github_api__validate_token "$1")" || return 1
  __github_rerun_workflow__http_opts="$(__github_api__http_opts "$__github_rerun_workflow__token")"
  __github_rerun_workflow__endpoint="$(__github_api__run_endpoint "$1")"

  http_post "${__github_rerun_workflow__endpoint}/rerun" "" "$__github_rerun_workflow__http_opts" > /dev/null
}

:<<'DOC'
Cancels a workflow run. Returns 0 on success, 1 on failure.

Usage: github_cancel_run "$run_options"
DOC
github_cancel_run() {
  __github_cancel_run__token="$(__github_api__validate_token "$1")" || return 1
  __github_cancel_run__http_opts="$(__github_api__http_opts "$__github_cancel_run__token")"
  __github_cancel_run__endpoint="$(__github_api__run_endpoint "$1")"

  http_post "${__github_cancel_run__endpoint}/cancel" "" "$__github_cancel_run__http_opts" > /dev/null
}

:<<'DOC'
Polls a workflow run until it reaches a terminal state (completed).
Returns the final run JSON.

Optional second argument: max attempts (default 60).
Optional third argument: interval in seconds (default 15).

Usage: github_wait_for_run_result "$run_options" [attempts] [interval]
DOC
github_wait_for_run_result() {
  __github_wait_for_run_result__options="$1"
  __github_wait_for_run_result__max_attempts="${2:-60}"
  __github_wait_for_run_result__interval="${3:-15}"

  __github_wait_for_run_result__attempt=1
  while [ "$__github_wait_for_run_result__attempt" -le "$__github_wait_for_run_result__max_attempts" ]; do
    __github_wait_for_run_result__run_json="$(github_get_run "$__github_wait_for_run_result__options")"
    __github_wait_for_run_result__status="$(@get "$__github_wait_for_run_result__run_json" '.status')"

    if [ "$__github_wait_for_run_result__status" = "completed" ]; then
      echo "$__github_wait_for_run_result__run_json"
      return 0
    fi

    sleep "$__github_wait_for_run_result__interval"
    __github_wait_for_run_result__attempt=$((__github_wait_for_run_result__attempt + 1))
  done

  error "Timed out waiting for run $(@get "$__github_wait_for_run_result__options" '.run_id') to complete"
  return 1
}

new_github_repo_options() {
  @obj \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.tag'   "" \
    '.token' ""
}

__github_api__tag_ref_endpoint() {
  __github_api__tag_ref_endpoint__endpoint="${__github_api__BASE}${__github_api__TAG_REF_ENDPOINT}"
  __github_api__tag_ref_endpoint__endpoint="$(__github_api__fill "$__github_api__tag_ref_endpoint__endpoint" owner "$1")"
  __github_api__tag_ref_endpoint__endpoint="$(__github_api__fill "$__github_api__tag_ref_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__tag_ref_endpoint__endpoint" tag "$1"
}

:<<'DOC'
Checks whether a tag ref exists on a GitHub repository.
Returns 0 if the tag exists, 1 otherwise.

Usage: github_tag_exists "$repo_options"
DOC
github_tag_exists() {
  __github_tag_exists__token="$(__github_api__validate_token "$1")" || return 1
  __github_tag_exists__http_opts="$(__github_api__http_opts "$__github_tag_exists__token")"
  __github_tag_exists__endpoint="$(__github_api__tag_ref_endpoint "$1")"

  http_get "$__github_tag_exists__endpoint" "$__github_tag_exists__http_opts" > /dev/null 2>&1
}

:<<'DOC'
Lists all v* tags on a GitHub repository.

Usage: github_list_tags "$repo_options"
DOC
github_list_tags() {
  __github_list_tags__owner="$(@get "$1" '.owner')"
  __github_list_tags__repo="$(@get "$1" '.repo')"
  __github_list_tags__token="$(__github_api__validate_token "$1")" || return 1
  __github_list_tags__http_opts="$(__github_api__http_opts "$__github_list_tags__token")"

  __github_list_tags__response="$(http_get \
    "${__github_api__BASE}/repos/${__github_list_tags__owner}/${__github_list_tags__repo}/tags?per_page=100" \
    "$__github_list_tags__http_opts")"

  @join "$(@filter "$(@pluck "$__github_list_tags__response" '.name')" 'startswith("v")')" "$__github_api__NL"
}

:<<'DOC'
Lists all release tag names on a GitHub repository.

Usage: github_list_release_tags "$repo_options"
DOC
github_list_release_tags() {
  __github_list_release_tags__owner="$(@get "$1" '.owner')"
  __github_list_release_tags__repo="$(@get "$1" '.repo')"
  __github_list_release_tags__token="$(__github_api__validate_token "$1")" || return 1
  __github_list_release_tags__http_opts="$(__github_api__http_opts "$__github_list_release_tags__token")"

  __github_list_release_tags__response="$(http_get \
    "${__github_api__BASE}/repos/${__github_list_release_tags__owner}/${__github_list_release_tags__repo}/releases?per_page=100" \
    "$__github_list_release_tags__http_opts")"

  @join "$(@pluck "$__github_list_release_tags__response" '.tag_name')" "$__github_api__NL"
}

__github_api__check_runs_endpoint() {
  __github_api__check_runs_endpoint__endpoint="${__github_api__BASE}${__github_api__CHECK_RUNS_ENDPOINT}"
  __github_api__check_runs_endpoint__endpoint="$(__github_api__fill "$__github_api__check_runs_endpoint__endpoint" owner "$1")"
  __github_api__check_runs_endpoint__endpoint="$(__github_api__fill "$__github_api__check_runs_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__check_runs_endpoint__endpoint" sha "$1"
}

:<<'DOC'
Implements <forge>_run_status (lib/forge/base.sh) for GitHub, which is not
selectable as the active forge but is asked by name.

Usage: github_run_status "$run_options"
DOC
github_run_status() {
  __github_run_status__endpoint="$(__github_api__check_runs_endpoint "$1")"
  __github_run_status__auth="$(__forge_base__auth_header Bearer "$(@get "$1" '.token' '')")"
  __github_run_status__http_opts="$(@patch "$(@obj '.accept' "application/vnd.github+json")" '.auth' "$__github_run_status__auth")"

  __github_run_status__checks="$(__forge_base__probe "$__github_run_status__endpoint" "$__github_run_status__http_opts")" || return 1
  if ! @defined "$__github_run_status__checks"; then
    __forge_base__not_carried
    return 0
  fi

  @jq "$__github_api__JQ_DIR/run_status.jq" "$__github_run_status__checks"
}
