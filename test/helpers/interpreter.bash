#!/usr/bin/env bash

# Shared loader for the op-interpreter contract test (test/interpreter.bats) and
# the registry regenerator (test/fixtures/engine/regenerate-registry.sh). Keeps
# the "what the engine basic fixture resolves" definition in one place.

INTERPRETER_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# Source the interpreter and load exactly the ops the engine smoke-test basic
# fixture targets: the global builtins (8 primitive types + the `==` operator)
# and the two std-lib ops the basic fixture calls, under their path-derived FQNs.
interpreter_load_basic() {
  source "$INTERPRETER_ROOT/interpreter/api.sh"

  interpreter__load_ops_tree "$INTERPRETER_ROOT/builtins" builtin

  source "$INTERPRETER_ROOT/lib/git/current-branch.op.sh"
  interpreter__load_op "git.current-branch" "@operation.current-branch"
  source "$INTERPRETER_ROOT/lib/log/info.op.sh"
  interpreter__load_op "log.info" "@operation.info"
}
