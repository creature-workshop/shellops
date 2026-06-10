#!/bin/sh

:<<'DOC'
Bats framework adapter for Test Impact Analysis (TIA).

The concrete, framework-aware leaf of the testing module: it teaches the adapter
registry how to run the bats shell-test framework. It satisfies the adapter
contract by defining the two contract functions for the "bats" id --
bats_run_selected <file>... and bats_run_all -- and self-registers on import.

Test files are passed as positional arguments (the calling convention of
testing_run, which forwards "$@" to <id>_run_selected), not as a JSON array, so
this adapter slots straight into the registry dispatch.
DOC

import "$SHELLOPS_DIR/lib/testing/adapter.sh"

:<<'DOC'
Echoes the bats binary to run, preferring the project's vendored copy, then
shellops' own, then any bats on PATH. Returns 1 (and echoes nothing) when none
is found.

The vendored copy under <root>/test/lib/bats-core/bin/bats is the canonical one
in shellops and its consumers; the $SHELLOPS_DIR fallback lets a scoped $PROJ
(e.g. a fixture tree) still find a runner.
DOC
__bats__binary() {
  if [ -x "$PROJ/test/lib/bats-core/bin/bats" ]; then
    printf '%s' "$PROJ/test/lib/bats-core/bin/bats"
    return 0
  fi
  if [ -x "$SHELLOPS_DIR/test/lib/bats-core/bin/bats" ]; then
    printf '%s' "$SHELLOPS_DIR/test/lib/bats-core/bin/bats"
    return 0
  fi
  if command -v bats >/dev/null 2>&1; then
    command -v bats
    return 0
  fi
  return 1
}

:<<'DOC'
Runs bats against the given test files, passing through its exit code.

Each argument is a test file path (typically $PROJ-relative, as produced by the
resolver). Fails (returns 1) when no files are given or no bats binary is found.

Usage: bats_run_selected <file>...
DOC
bats_run_selected() {
  if [ "$#" -eq 0 ]; then
    error "bats_run_selected: no test files specified"
    return 1
  fi

  __bats_run_selected__bin="$(__bats__binary)"
  if [ -z "$__bats_run_selected__bin" ]; then
    error "bats_run_selected: no bats binary found"
    return 1
  fi

  "$__bats_run_selected__bin" "$@"
}

:<<'DOC'
Runs the project's full bats suite -- every .bats file under $PROJ/test --
passing through the aggregate exit code.

Vendored test libraries (test/lib/bats-*) and hidden paths are skipped so the
adapter never recurses into the bats framework's own tests. Fails (returns 1)
when $PROJ/test is absent or no bats binary is found.

Usage: bats_run_all
DOC
bats_run_all() {
  if [ ! -d "$PROJ/test" ]; then
    error "bats_run_all: no test directory at $PROJ/test"
    return 1
  fi

  __bats_run_all__bin="$(__bats__binary)"
  if [ -z "$__bats_run_all__bin" ]; then
    error "bats_run_all: no bats binary found"
    return 1
  fi

  find "$PROJ/test" -type f -name '*.bats' \
    -not -path '*/.*' -not -path '*/lib/bats-*/*' \
    -exec "$__bats_run_all__bin" {} +
}

:<<'DOC'
Prints the bats suite-config JSON Schema fragment: the manifest-facing override
surface for a bats suite. It pins runner to "bats" via const, exposes bats's
file/glob layout fields (root/glob/exclude) as optional overrides, and rejects
foreign fields with additionalProperties:false (so a bats suite cannot carry a
cargo-only field, and vice versa). bats contributes no discovery strategies of
its own -- it runs on the universal set (colocate/stem/default), which the
composer injects into every runner's `discovery` enum -- so the fragment names no
discovery strategies. The composer inlines this into the discriminated-union
`suites` schema.

Usage: bats_suite_schema
DOC
bats_suite_schema() {
  cat "$SHELLOPS_DIR/lib/testing/frameworks/bats/suite.schema.json"
}

:<<'DOC'
Prints bats's default suite config -- its file/glob conventions -- which the
resolver consumes when a manifest sets no overrides. With no overrides, a bare
{ "runner": "bats" } suite resolves tests under "test" matching "*.bats" via the
colocate+stem discovery strategies.

Usage: bats_suite_defaults
DOC
bats_suite_defaults() {
  @obj \
    '.runner' "bats" \
    '.root' "test" \
    '.glob' "*.bats" \
    '.discovery' "$(@arr colocate stem)"
}

# Self-register, idempotently: a second import must not double-register.
testing_adapter_registered "bats" || testing_register_adapter "bats"
