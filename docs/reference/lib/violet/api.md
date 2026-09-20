# lib/violet/api.sh (module)

Violet legibility linter automation API.

Provides assertion and execution helpers for violet-lint, used by CI jobs
to enforce code legibility thresholds on any repository. Installation is
expected to be handled via ops.lock.

## Public functions

### `violet_assert_installed`

Asserts that violet is available on PATH. Returns 1 with a hint pointing to
the ops.lock entry needed to install it if it is missing.

  violet_assert_installed

### `violet_lint`

Runs violet on one or more paths and exits non-zero on violations.
Errors with an ops.lock hint if violet is not installed.

  violet_lint .
  violet_lint src/ --quiet
  violet_lint . --config path/to/violet.yaml

## Private functions


