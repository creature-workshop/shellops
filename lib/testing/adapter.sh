#!/usr/bin/env bash

:<<'DOC'
Adapter registry and contract -- the only TIA layer allowed to know a framework,
and only behind a tiny contract.

An adapter is a set of namespaced functions that know how to run one test
framework. It is identified by an id (e.g. "bats", "gotest") and must implement
the contract: for id <X>, the functions <X>_run_selected <file>... and
<X>_run_all. The contract is a single declared list of suffixes, so growing it
is a one-line change here rather than edits scattered across forwarders.

Unlike a single-select dispatcher, this is a registry: many adapters register at
once (no global "active backend" env var), they live inside this module, and the
contract is validated at registration time rather than merely documented -- a
misspelt or missing function fails loudly, naming the offenders.
DOC

# The adapter contract: every registered adapter <id> must define a function
# named <id>_<suffix> for each suffix in this struct array.
__testing_adapter__CONTRACT="${__testing_adapter__CONTRACT:-$(@arr run_selected run_all)}"

# Registry of adapter ids as a struct string array.
__testing_adapter__REGISTRY="${__testing_adapter__REGISTRY:-$(@arr)}"

:<<'DOC'
Registers an adapter by id after validating that it satisfies the contract.

Fails loudly (returns 1) when any contract function is missing, naming every
absent function so the gap is obvious at load time.

Usage: testing_register_adapter "<id>"
DOC
testing_register_adapter() {
  __testing_register_adapter__missing="$(__testing_adapter__missing_contract "$1")"
  if [ -n "$__testing_register_adapter__missing" ]; then
    error "testing_register_adapter: adapter '$1' missing contract function(s): $__testing_register_adapter__missing"
    return 1
  fi

  __testing_adapter__REGISTRY="$(@push "$__testing_adapter__REGISTRY" "$(@wrap "$1")")"
}

:<<'DOC'
Returns 0 if an adapter is registered under the given id, 1 otherwise.

Usage: testing_adapter_registered "<id>"
DOC
testing_adapter_registered() {
  [ "$(@find __testing_adapter__id_eq "$__testing_adapter__REGISTRY" "$1")" != "null" ]
}

:<<'DOC'
Returns the registered adapter ids as a sorted struct array ("[]" when none).

Usage: testing_adapter_ids
DOC
testing_adapter_ids() {
  @unique "$__testing_adapter__REGISTRY"
}

:<<'DOC'
Runs an adapter. With no files, invokes <id>_run_all; with files, invokes
<id>_run_selected "$@". Fails (returns 1) when the id is not registered.

Usage:
  testing_run "<id>"
  testing_run "<id>" file...
DOC
testing_run() {
  __testing_run__id="$1"
  shift

  if ! testing_adapter_registered "$__testing_run__id"; then
    error "testing_run: no adapter registered for '$__testing_run__id'"
    return 1
  fi

  if [ "$#" -eq 0 ]; then
    "${__testing_run__id}_run_all"
  else
    "${__testing_run__id}_run_selected" "$@"
  fi
}

:<<'DOC'
Echoes the comma-separated contract functions <id> fails to define (empty when
the adapter is complete).

  $1 id
DOC
__testing_adapter__missing_contract() {
  __testing_adapter__missing_contract__fns="$(@map \
    __testing_adapter__missing_fn "$__testing_adapter__CONTRACT" "$1")"
  @join "$(@filter "$__testing_adapter__missing_contract__fns" '. != ""')" ", "
}

:<<'DOC'
Maps one contract suffix to the function name "<id>_<suffix>" when that function
is undefined, or to "" when it is defined.

  $1 suffix (wrapped)   $2 id
DOC
__testing_adapter__missing_fn() {
  __testing_adapter__missing_fn__fn="${2}_$(@unwrap "$1")"
  if command -v "$__testing_adapter__missing_fn__fn" >/dev/null 2>&1; then
    printf ''
  else
    printf '%s' "$__testing_adapter__missing_fn__fn"
  fi
}

:<<'DOC'
@find predicate: true when a registry element equals the target id.

  $1 element (wrapped)   $2 target id
DOC
__testing_adapter__id_eq() {
  [ "$(@unwrap "$1")" = "$2" ]
}
