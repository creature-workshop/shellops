# lib/github/actions.sh (fragment)

GitHub Actions: dispatching a workflow, listing and reading its runs, and waiting on one.

## Public functions

### `github__dispatch_workflow`

Dispatches a GitHub Actions workflow on a given ref.

Usage: github__dispatch_workflow "$dispatch_options"

### `github__list_workflow_runs`

Lists workflow runs, optionally filtered by branch/ref and event type.
Returns the raw JSON response from the GitHub API.

Usage: github__list_workflow_runs "$dispatch_options"

### `github__wait_for_run_start`

Waits for a dispatched workflow to be picked up as a run.
Returns the run JSON once it appears, or returns 1 on timeout.

Expects dispatch_options with owner, repo, workflow, ref, token.
Optional second argument: max attempts (default 10).
Optional third argument: interval in seconds (default 5).

Usage: github__wait_for_run_start "$dispatch_options" [attempts] [interval]

### `github__get_run`

Gets a single workflow run by ID.

Usage: github__get_run "$run_options"

### `github__rerun_workflow`

Re-runs a workflow run. Returns 0 on success, 1 on failure.

Usage: github__rerun_workflow "$run_options"

### `github__cancel_run`

Cancels a workflow run. Returns 0 on success, 1 on failure.

Usage: github__cancel_run "$run_options"

### `github__wait_for_run_result`

Polls a workflow run until it reaches a terminal state (completed).
Returns the final run JSON.

Optional second argument: max attempts (default 60).
Optional third argument: interval in seconds (default 15).

Usage: github__wait_for_run_result "$run_options" [attempts] [interval]

## Private functions


