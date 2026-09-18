#!/bin/sh

:<<'FRAGMENT'
GitHub Actions: dispatching a workflow, listing and reading its runs, and waiting on one.
FRAGMENT

:<<'PUB_FUN'
Dispatches a GitHub Actions workflow on a given ref.

Usage: github_dispatch_workflow "$dispatch_options"
PUB_FUN
github_dispatch_workflow() {
  __github_dispatch_workflow__token="$(__github_api__validate_token "$1")" || return 1
  __github_dispatch_workflow__http_opts="$(__github_api__http_opts "$__github_dispatch_workflow__token")"
  __github_dispatch_workflow__ref="$(@get "$1" '.ref')"
  __github_dispatch_workflow__endpoint="$(__github_api__dispatch_endpoint "$1")"
  __github_dispatch_workflow__body="$(@obj '.ref' "$__github_dispatch_workflow__ref")"

  http_post "$__github_dispatch_workflow__endpoint" "$__github_dispatch_workflow__body" "$__github_dispatch_workflow__http_opts"
}

:<<'PUB_FUN'
Lists workflow runs, optionally filtered by branch/ref and event type.
Returns the raw JSON response from the GitHub API.

Usage: github_list_workflow_runs "$dispatch_options"
PUB_FUN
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

:<<'PUB_FUN'
Waits for a dispatched workflow to be picked up as a run.
Returns the run JSON once it appears, or returns 1 on timeout.

Expects dispatch_options with owner, repo, workflow, ref, token.
Optional second argument: max attempts (default 10).
Optional third argument: interval in seconds (default 5).

Usage: github_wait_for_run_start "$dispatch_options" [attempts] [interval]
PUB_FUN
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

:<<'PUB_FUN'
Gets a single workflow run by ID.

Usage: github_get_run "$run_options"
PUB_FUN
github_get_run() {
  __github_get_run__token="$(__github_api__validate_token "$1")" || return 1
  __github_get_run__http_opts="$(__github_api__http_opts "$__github_get_run__token")"
  __github_get_run__endpoint="$(__github_api__run_endpoint "$1")"

  http_get "$__github_get_run__endpoint" "$__github_get_run__http_opts"
}

:<<'PUB_FUN'
Re-runs a workflow run. Returns 0 on success, 1 on failure.

Usage: github_rerun_workflow "$run_options"
PUB_FUN
github_rerun_workflow() {
  __github_rerun_workflow__token="$(__github_api__validate_token "$1")" || return 1
  __github_rerun_workflow__http_opts="$(__github_api__http_opts "$__github_rerun_workflow__token")"
  __github_rerun_workflow__endpoint="$(__github_api__run_endpoint "$1")"

  http_post "${__github_rerun_workflow__endpoint}/rerun" "" "$__github_rerun_workflow__http_opts" > /dev/null
}

:<<'PUB_FUN'
Cancels a workflow run. Returns 0 on success, 1 on failure.

Usage: github_cancel_run "$run_options"
PUB_FUN
github_cancel_run() {
  __github_cancel_run__token="$(__github_api__validate_token "$1")" || return 1
  __github_cancel_run__http_opts="$(__github_api__http_opts "$__github_cancel_run__token")"
  __github_cancel_run__endpoint="$(__github_api__run_endpoint "$1")"

  http_post "${__github_cancel_run__endpoint}/cancel" "" "$__github_cancel_run__http_opts" > /dev/null
}

:<<'PUB_FUN'
Polls a workflow run until it reaches a terminal state (completed).
Returns the final run JSON.

Optional second argument: max attempts (default 60).
Optional third argument: interval in seconds (default 15).

Usage: github_wait_for_run_result "$run_options" [attempts] [interval]
PUB_FUN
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
