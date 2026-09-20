# lib/github/actions.sh (fragment)

GitHub Actions: dispatching a workflow, listing and reading its runs, and waiting on one.

## Public functions

### `github_dispatch_workflow`

Dispatches a GitHub Actions workflow on a given ref.

Usage: github_dispatch_workflow "$dispatch_options"

### `github_list_workflow_runs`

Lists workflow runs, optionally filtered by branch/ref and event type.
Returns the raw JSON response from the GitHub API.

Usage: github_list_workflow_runs "$dispatch_options"

### `github_wait_for_run_start`

Waits for a dispatched workflow to be picked up as a run.
Returns the run JSON once it appears, or returns 1 on timeout.

Expects dispatch_options with owner, repo, workflow, ref, token.
Optional second argument: max attempts (default 10).
Optional third argument: interval in seconds (default 5).

Usage: github_wait_for_run_start "$dispatch_options" [attempts] [interval]

### `github_get_run`

Gets a single workflow run by ID.

Usage: github_get_run "$run_options"

### `github_rerun_workflow`

Re-runs a workflow run. Returns 0 on success, 1 on failure.

Usage: github_rerun_workflow "$run_options"

### `github_cancel_run`

Cancels a workflow run. Returns 0 on success, 1 on failure.

Usage: github_cancel_run "$run_options"

### `github_wait_for_run_result`

Polls a workflow run until it reaches a terminal state (completed).
Returns the final run JSON.

Optional second argument: max attempts (default 60).
Optional third argument: interval in seconds (default 15).

Usage: github_wait_for_run_result "$run_options" [attempts] [interval]

## Private functions


