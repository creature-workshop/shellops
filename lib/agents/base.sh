#!/bin/sh

import "$SHELLOPS_DIR/lib/manifest/api.sh"

:<<'DOC'
Common base for the agent adaptors, the bottom of the agents sandwich:

  lib/agents/api.sh        facade  -- agents_* dispatchers, selection, composites
  lib/agents/<id>/api.sh   adaptor -- <id>_* implementations, one provider each
  lib/agents/base.sh       base    -- the option shape and the contract (here)

This layer knows nothing about which provider is selected. It holds the one
option constructor every adaptor reads, a superset across providers so a
backend ignores the keys it has no use for, and what the manifest declares
about providers.

Adaptor contract -- every lib/agents/<id>/api.sh implements these, which the
facade dispatches to as agents_<op>; the registry refuses an adaptor missing
any of them:

  <id>_token_env_name       the environment variable that carries its key
  <id>_run                  create an agent and its first run
  <id>_followup             a further run on an existing agent
  <id>_get_run              one run: status, result, what it opened
  <id>_list_agents          the caller's agents, newest first
  <id>_list_runs            an agent's runs, newest first
  <id>_cancel               cancel a run
  <id>_archive              archive an agent
  <id>_artifacts            the files an agent produced
  <id>_list_models          the model ids the provider accepts

Every call takes the options struct first and prints a struct or an array;
exit status is reserved for failure. The record <id>_get_run prints carries
three fields in the facade's vocabulary, whatever the provider's own: .status,
one of CREATING, RUNNING, FINISHED, ERROR, CANCELLED or EXPIRED; .result, the
final reply once the run has one; and .reviews, the URLs of the reviews it
opened, empty when it opened none. The composites above read nothing else.
DOC

:<<'DOC'
Prints the adaptor ids the manifest declares under agents.providers, as an
array; empty when it declares none.
DOC
agents_declared_providers() {
  @keys "$(__agents_base__declared)"
}

:<<'DOC'
Prints the manifest's sole declared provider; nothing when it declares none
or several, since with several the caller names one.
DOC
agents_sole_provider() {
  __agents_sole_provider__ids="$(agents_declared_providers)"
  if [ "$(@len "$__agents_sole_provider__ids")" -eq 1 ]; then
    @unwrap "$(@first "$__agents_sole_provider__ids")"
  fi
}

:<<'DOC'
Prints the manifest's agents.providers object, empty when the manifest
declares none.
DOC
__agents_base__declared() {
  __agents_base__declared__providers="$(manifest_get agents_providers)"
  if @defined "$__agents_base__declared__providers"; then
    printf '%s\n' "$__agents_base__declared__providers"
  else
    @obj
  fi
}

:<<'DOC'
Prints the manifest's block for the provider $1, empty when it declares
none for it.
DOC
__agents_base__declared_block() {
  if ! @defined "$1"; then
    @obj
    return 0
  fi
  @get "$(__agents_base__declared)" ".\"$1\"" "$(@obj)"
}

:<<'DOC'
Prints the run options every adaptor reads, for the provider $1 when given,
else the manifest's sole declared provider: that provider's manifest block
supplies the environment defaults (ADR 000004), and a caller sets what
differs before passing the result to the facade. The model has no default
here: it depends on the task, so a caller names one per run or takes the
provider's own.

  provider        the adaptor id; empty selects through the manifest, then
                  SHELLOPS_AGENTS
  api_key         the provider's key; empty reads the adaptor's token variable
  repo            the repository URL the agent works in; empty runs without one
  ref             the branch or commit the agent starts from
  model           an explicit model id; empty takes the provider's default
  env_type        cloud, pool or machine
  env_name        the pool, machine or named environment; empty is the default
  name            the agent's display name; empty derives it from the prompt
  open_review     whether the provider opens a review when a run ends
  budget_secs     how long agents_poll waits before giving up
  poll_secs       how long agents_poll sleeps between reads

Usage: agents_new_run_options [provider]
DOC
agents_new_run_options() {
  __agents_new_run_options__id="${1:-$(agents_sole_provider)}"
  __agents_new_run_options__block="$(__agents_base__declared_block "$__agents_new_run_options__id")"
  @obj \
    '.provider'    "$__agents_new_run_options__id" \
    '.api_key'     "" \
    '.repo'        "" \
    '.ref'         "main" \
    '.model'       "" \
    '.env_type'    "$(@get "$__agents_new_run_options__block" '.env.type' cloud)" \
    '.env_name'    "$(@get "$__agents_new_run_options__block" '.env.name' '')" \
    '.name'        "" \
    '.open_review' false \
    '.budget_secs' 1800 \
    '.poll_secs'   10
}
