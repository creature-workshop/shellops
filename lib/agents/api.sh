#!/bin/sh

import "$SHELLOPS_DIR/lib/agents/base.sh"

:<<'DOC'
Agents facade, the top of the agents sandwich: a registry of provider
adaptors (ADR 000003), a selection (ADR 000004), and one agents_<op> per
contract verb that forwards to <selected>_<op>. Downstream callers never
name a provider.

  options="$(@set "$(agents_new_run_options)" '.repo' "$url")"
  started="$(agents_run "$options" "$prompt_text")"
  record="$(agents_get_run "$options" "$(@get "$started" '.agent_id')" "$(@get "$started" '.run_id')")"

Every registered adaptor is also callable under its own name (ADR 000005):
import lib/agents/<id>/api.sh and call <id>_<op> directly.

Selection, first source that answers wins: the options' .provider, then the
manifest's sole entry under agents.providers, then SHELLOPS_AGENTS. None of
them answering is a failure naming the declared and the registered ids,
never a guess; a manifest declaring several providers is a caller naming
one per run.
DOC

__agents_api__CONTRACT="$(@arr token_env_name run followup get_run list_agents list_runs cancel archive artifacts list_models)"
__agents_api__REGISTRY="${__agents_api__REGISTRY:-$(@arr)}"
__agents_api__NL="$(printf '\nx')"
__agents_api__NL="${__agents_api__NL%x}"

:<<'DOC'
Prints the contract functions the adaptor $1 does not define, comma
separated; nothing when it defines them all.
DOC
__agents_api__missing_contract() {
  __agents_api__missing_contract__fns="$(@map __agents_api__missing_fn "$__agents_api__CONTRACT" "$1")"
  @join "$(@filter "$__agents_api__missing_contract__fns" '. != ""')" ", "
}

:<<'DOC'
Prints the function <$2>_<$1> when it is not defined, nothing when it is.
DOC
__agents_api__missing_fn() {
  __agents_api__missing_fn__fn="${2}_$(@unwrap "$1")"
  if command -v "$__agents_api__missing_fn__fn" >/dev/null 2>&1; then
    printf ''
  else
    printf '%s' "$__agents_api__missing_fn__fn"
  fi
}

:<<'DOC'
Registers the adaptor $1 so the facade can select it. Fails naming the
contract functions it lacks.

Usage: agents_register_adaptor cursor
DOC
agents_register_adaptor() {
  __agents_register_adaptor__missing="$(__agents_api__missing_contract "$1")"
  if @defined "$__agents_register_adaptor__missing"; then
    error "agents_register_adaptor: adaptor '$1' missing contract function(s): $__agents_register_adaptor__missing"
    return 1
  fi
  __agents_api__REGISTRY="$(@push "$__agents_api__REGISTRY" "$(@wrap "$1")")"
}

:<<'DOC'
Prints the registered adaptor ids, as an array.
DOC
agents_adaptor_ids() {
  @unique "$__agents_api__REGISTRY"
}

:<<'DOC'
Prints true when the adaptor $1 is registered, false otherwise.
DOC
agents_adaptor_registered() {
  @join "$(agents_adaptor_ids)" "$__agents_api__NL" | @succeeds grep -qxF -- "$1"
}

:<<'DOC'
Prints the id the run options $1 select: the options' provider, else the
manifest's sole declared provider, else SHELLOPS_AGENTS. Fails when none
answers or the answer is not a registered adaptor.

Usage: agents_selected "$options"
DOC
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

:<<'DOC'
Prints the run options $1 with .api_key filled from the selected adaptor's
token variable when the caller left it empty. Fails naming the variable
when neither carries a key.

Usage: options="$(agents_with_key "$options")"
DOC
agents_with_key() {
  __agents_with_key__id="$(agents_selected "$1")" || return 1
  __agents_with_key__key="$(@option "$1" 'api_key' '')"
  if @defined "$__agents_with_key__key"; then
    printf '%s\n' "$1"
    return 0
  fi
  __agents_with_key__var="$("${__agents_with_key__id}_token_env_name")"
  eval "__agents_with_key__key=\"\${${__agents_with_key__var}:-}\""
  if ! @defined "$__agents_with_key__key"; then
    error "agents: no key for provider '$__agents_with_key__id'; set $__agents_with_key__var"
    return 1
  fi
  @set "$1" '.api_key' "$__agents_with_key__key"
}

:<<'DOC'
Dispatches the contract verb $1 on the adaptor the options $2 select, with
the options and every following argument.
DOC
__agents_api__dispatch() {
  __agents_api__dispatch__verb="$1"
  shift
  __agents_api__dispatch__id="$(agents_selected "$1")" || return 1
  "${__agents_api__dispatch__id}_${__agents_api__dispatch__verb}" "$@"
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
