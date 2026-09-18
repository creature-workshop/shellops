#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/agents/base.sh" \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/kinds/api.sh"

:<<'MODULE'
Agents facade, the top of the agents sandwich: a registry of provider
adaptors (ADR 000003), a selection (ADR 000004), and one agents_<op> per
contract verb that forwards to <selected>_<op>. Downstream callers never
name a provider.

  options="$(@set "$(agents_new_run_options)" '.repo' "$url")"
  started="$(agents_run "$options" "$prompt_text")"
  status="$(agents_poll "$options" "$(@get "$started" '.agent_id')" "$(@get "$started" '.run_id')")"

An adaptor is authored as an @agent.<id> structural contract in
lib/agents/<id>/<id>.agent.op.sh and found by being there: on import this
facade scans lib/agents for the kind, re-homes each contract's roles to
<id>_<op>, with a dash in the id spelled as an underscore the way every kind
does, and registers it, fingerprinting the key variable it names. Every
registered adaptor is also callable under its own name (ADR 000005): import
this facade and call <id>_<op> directly.

Selection, first source that answers wins: the options' .provider, then the
manifest's sole entry under agents.providers, then SHELLOPS_AGENTS. None of
them answering is a failure naming the declared and the registered ids,
never a guess; a manifest declaring several providers is a caller naming
one per run.
MODULE

__agents_api__CONTRACT="$(@arr token_env_name run followup get_run list_agents list_runs cancel archive artifacts list_models)"
__agents_api__REGISTRY="${__agents_api__REGISTRY:-$(@arr)}"
__agents_api__TERMINAL="$(@arr FINISHED ERROR CANCELLED EXPIRED)"
__agents_api__NL="$(printf '\nx')"
__agents_api__NL="${__agents_api__NL%x}"

:<<'FUN'
Prints the name of the plain function that is the contract verb $2 of the
adaptor $1: the adaptor's id with dashes turned to underscores, then the
verb.

  __agents_api__fn cursor-cli run  ->  cursor_cli_run
FUN
__agents_api__fn() {
  kinds_fn "$1" "$2"
}

:<<'FUN'
Prints the contract functions the adaptor $1 does not define, comma
separated; nothing when it defines them all.
FUN
__agents_api__missing_contract() {
  __agents_api__missing_contract__fns="$(@map __agents_api__missing_fn "$__agents_api__CONTRACT" "$1")"
  @join "$(@filter "$__agents_api__missing_contract__fns" '. != ""')" ", "
}

:<<'FUN'
Prints the function <$2>_<$1> when it is not defined, nothing when it is.
FUN
__agents_api__missing_fn() {
  __agents_api__missing_fn__fn="$(__agents_api__fn "$2" "$(@unwrap "$1")")"
  if command -v "$__agents_api__missing_fn__fn" >/dev/null 2>&1; then
    printf ''
  else
    printf '%s' "$__agents_api__missing_fn__fn"
  fi
}

:<<'PUB_FUN'
Registers the adaptor $1 so the facade can select it, and declares the
variable carrying its key as a fingerprinted secret, so a job's report shows
the key's digest and never its value. Fails naming the contract functions
the adaptor lacks.

Usage: agents_register_adaptor cursor
PUB_FUN
agents_register_adaptor() {
  __agents_register_adaptor__missing="$(__agents_api__missing_contract "$1")"
  if @defined "$__agents_register_adaptor__missing"; then
    error "agents_register_adaptor: adaptor '$1' missing contract function(s): $__agents_register_adaptor__missing"
    return 1
  fi
  fingerprint_secret "$("$(__agents_api__fn "$1" token_env_name)")"
  __agents_api__REGISTRY="$(@push "$__agents_api__REGISTRY" "$(@wrap "$1")")"
}

:<<'PUB_FUN'
Loads the @agent.<id> contract, whose plugin file this facade has imported,
and registers it: the interpreter re-homes its roles to <id>_<role>, once,
and the registry checks the contract. A second call is a no-op.

Usage: agents_load_adaptors
PUB_FUN
agents_load_adaptor() {
  if @is_true "$(agents_adaptor_registered "$1")"; then
    return 0
  fi
  command -v interpreter_load_agent >/dev/null 2>&1 \
    || import "$SHELLOPS_DIR/interpreter/api.sh"
  command -v "$(__agents_api__fn "$1" run)" >/dev/null 2>&1 \
    || interpreter_load_agent "$1" "@agent.$1" \
    || return 1
  agents_register_adaptor "$1"
}

:<<'PUB_FUN'
Scans the directory $1, lib/agents by default, for the @agent contracts,
one <id>/<id>.agent.op.sh each; imports every one and loads it by its stem,
so an adaptor is found by being there rather than named here.

Usage: agents_load_adaptors [dir]
PUB_FUN
# shellcheck disable=SC2120  # the directory is optional; the tail below passes none
agents_load_adaptors() {
  __agents_load_adaptors__dir="${1:-$SHELLOPS_DIR/lib/agents}"
  for __agents_load_adaptors__file in "$__agents_load_adaptors__dir"/*/*.agent.op.sh; do
    [ -f "$__agents_load_adaptors__file" ] || continue
    import "$__agents_load_adaptors__file" || return 1
    __agents_load_adaptors__id="${__agents_load_adaptors__file##*/}"
    agents_load_adaptor "${__agents_load_adaptors__id%.agent.op.sh}" || return 1
  done
}

:<<'PUB_FUN'
Prints the registered adaptor ids, as an array.
PUB_FUN
agents_adaptor_ids() {
  @unique "$__agents_api__REGISTRY"
}

:<<'PUB_FUN'
Prints true when the adaptor $1 is registered, false otherwise.
PUB_FUN
agents_adaptor_registered() {
  @join "$(agents_adaptor_ids)" "$__agents_api__NL" | @succeeds grep -qxF -- "$1"
}

:<<'PUB_FUN'
Prints the id the run options $1 select: the options' provider, else the
manifest's sole declared provider, else SHELLOPS_AGENTS. Fails when none
answers or the answer is not a registered adaptor.

Usage: agents_selected "$options"
PUB_FUN
agents_selected() {
  __agents_selected__id="$(@option "$1" 'provider' '')"
  if ! @defined "$__agents_selected__id"; then
    __agents_selected__id="$(agents_sole_provider)"
  fi
  if ! @defined "$__agents_selected__id"; then
    __agents_selected__id="${SHELLOPS_AGENTS:-}"
  fi
  if ! @defined "$__agents_selected__id"; then
    error "agents: no provider selected; pass one in the options, declare exactly one under agents.providers in manifest.json, or set SHELLOPS_AGENTS (declared: $(@join "$(agents_declared_providers)" ', '); registered: $(@join "$(agents_adaptor_ids)" ', '))"
    return 1
  fi
  if ! @is_true "$(agents_adaptor_registered "$__agents_selected__id")"; then
    error "agents: provider '$__agents_selected__id' is not registered (registered: $(@join "$(agents_adaptor_ids)" ', '))"
    return 1
  fi
  printf '%s\n' "$__agents_selected__id"
}

:<<'PUB_FUN'
Prints the run options $1 with .api_key filled from the selected adaptor's
token variable when the caller left it empty. Fails naming the variable
when neither carries a key.

Usage: options="$(agents_with_key "$options")"
PUB_FUN
agents_with_key() {
  __agents_with_key__id="$(agents_selected "$1")" || return 1
  __agents_with_key__key="$(@option "$1" 'api_key' '')"
  if @defined "$__agents_with_key__key"; then
    printf '%s\n' "$1"
    return 0
  fi
  __agents_with_key__var="$("$(__agents_api__fn "$__agents_with_key__id" token_env_name)")"
  eval "__agents_with_key__key=\"\${${__agents_with_key__var}:-}\""
  if ! @defined "$__agents_with_key__key"; then
    error "agents: no key for provider '$__agents_with_key__id'; set $__agents_with_key__var"
    return 1
  fi
  @set "$1" '.api_key' "$__agents_with_key__key"
}

:<<'PUB_FUN'
Prints the run options $1 with the key $2 set to $3 inside the selected
provider's own block, so a caller can set a provider option without naming
the provider. Fails as agents_selected does.

  agents_set_provider_option "$options" '.env.type' pool  ->  {..., "cursor":{"env":{"type":"pool"}}}
PUB_FUN
agents_set_provider_option() {
  __agents_set_provider_option__id="$(agents_selected "$1")" || return 1
  @set "$1" ".\"$__agents_set_provider_option__id\"$2" "$3"
}

:<<'FUN'
Dispatches the contract verb $1 on the adaptor the options $2 select, with
the options and every following argument.
FUN
__agents_api__dispatch() {
  __agents_api__dispatch__verb="$1"
  shift
  __agents_api__dispatch__id="$(agents_selected "$1")" || return 1
  "$(__agents_api__fn "$__agents_api__dispatch__id" "$__agents_api__dispatch__verb")" "$@"
}

agents_token_env_name() { __agents_api__dispatch token_env_name "$@"; }
agents_run()            { __agents_api__dispatch run "$@"; }
agents_followup()       { __agents_api__dispatch followup "$@"; }
agents_get_run()        { __agents_api__dispatch get_run "$@"; }
agents_list_agents()    { __agents_api__dispatch list_agents "$@"; }
agents_list_runs()      { __agents_api__dispatch list_runs "$@"; }
agents_cancel()         { __agents_api__dispatch cancel "$@"; }
agents_archive()        { __agents_api__dispatch archive "$@"; }
agents_artifacts()      { __agents_api__dispatch artifacts "$@"; }
agents_list_models()    { __agents_api__dispatch list_models "$@"; }

:<<'PUB_FUN'
Prints true when the run status $1 is one a run never leaves, false while
the run is still going.
PUB_FUN
agents_run_is_terminal() {
  @join "$__agents_api__TERMINAL" "$__agents_api__NL" | @succeeds grep -qxF -- "$1"
}

:<<'PUB_FUN'
Reads the run $3 on the agent $2 until it reaches a terminal status, sleeping
the options' poll_secs between reads, and prints that status. Gives up after
the options' budget_secs and fails; the run itself is left to the caller,
who may cancel it.

Usage: status="$(agents_poll "$options" "$agent_id" "$run_id")"
PUB_FUN
agents_poll() {
  __agents_poll__budget="$(@option "$1" 'budget_secs' 1800)"
  __agents_poll__interval="$(@option "$1" 'poll_secs' 10)"
  __agents_poll__deadline=$(( $(date +%s) + __agents_poll__budget ))
  while :; do
    __agents_poll__run="$(agents_get_run "$1" "$2" "$3")" || return 1
    __agents_poll__status="$(@get "$__agents_poll__run" '.status' '')"
    if @is_true "$(agents_run_is_terminal "$__agents_poll__status")"; then
      printf '%s\n' "$__agents_poll__status"
      return 0
    fi
    if [ "$(date +%s)" -ge "$__agents_poll__deadline" ]; then
      error "agents: run $3 on $2 still $__agents_poll__status after the budget of ${__agents_poll__budget}s"
      return 1
    fi
    log "agents: run $3 on $2 is $__agents_poll__status"
    sleep "$__agents_poll__interval"
  done
}

:<<'PUB_FUN'
Prints the final reply of the run $3 on the agent $2, nothing while it has
none.
PUB_FUN
agents_result() {
  __agents_result__run="$(agents_get_run "$1" "$2" "$3")" || return 1
  @get "$__agents_result__run" '.result' ''
}

:<<'PUB_FUN'
Prints the URLs of the reviews the agent $2 opened on the run $3, as an
array; empty when it opened none.
PUB_FUN
agents_review_urls() {
  __agents_review_urls__run="$(agents_get_run "$1" "$2" "$3")" || return 1
  @get "$__agents_review_urls__run" '.reviews' "$(@arr)"
}

# shellcheck disable=SC2119
agents_load_adaptors
