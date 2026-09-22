# lib/agents/api.sh (module)

Agents facade, the top of the agents sandwich: a registry of provider
adaptors (ADR 000003), a selection (ADR 000004), and one agents_<op> per
contract verb that forwards to <selected>_<op>. Downstream callers never
name a provider.

  options="$(@set "$(agents__new_run_options)" '.repo' "$url")"
  started="$(agents__run "$options" "$prompt_text")"
  status="$(agents__poll "$options" "$(@get "$started" '.agent_id')" "$(@get "$started" '.run_id')")"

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

## Public functions

### `agents__register_adaptor`

Registers the adaptor $1 so the facade can select it, and declares the
variable carrying its key as a fingerprinted secret, so a job's report shows
the key's digest and never its value. Fails naming the contract functions
the adaptor lacks.

Usage: agents__register_adaptor cursor

### `agents__load_adaptor`

Loads the @agent.<id> contract, whose plugin file this facade has imported,
and registers it: the interpreter re-homes its roles to <id>_<role>, once,
and the registry checks the contract. A second call is a no-op.

Usage: agents__load_adaptors

### `agents__load_adaptors`

Scans the directory $1, lib/agents by default, for the @agent contracts,
one <id>/<id>.agent.op.sh each; imports every one and loads it by its stem,
so an adaptor is found by being there rather than named here.

Usage: agents__load_adaptors [dir]

### `agents__adaptor_ids`

Prints the registered adaptor ids, as an array.

### `agents__adaptor_registered`

Prints true when the adaptor $1 is registered, false otherwise.

### `agents__selected`

Prints the id the run options $1 select: the options' provider, else the
manifest's sole declared provider, else SHELLOPS_AGENTS. Fails when none
answers or the answer is not a registered adaptor.

Usage: agents__selected "$options"

### `agents__with_key`

Prints the run options $1 with .api_key filled from the selected adaptor's
token variable when the caller left it empty. Fails naming the variable
when neither carries a key.

Usage: options="$(agents__with_key "$options")"

### `agents__set_provider_option`

Prints the run options $1 with the key $2 set to $3 inside the selected
provider's own block, so a caller can set a provider option without naming
the provider. Fails as agents__selected does.

  agents__set_provider_option "$options" '.env.type' pool  ->  {..., "cursor":{"env":{"type":"pool"}}}

### `agents__token_env_name`

*Undocumented.*

### `agents__run`

*Undocumented.*

### `agents__followup`

*Undocumented.*

### `agents__get_run`

*Undocumented.*

### `agents__list_agents`

*Undocumented.*

### `agents__list_runs`

*Undocumented.*

### `agents__cancel`

*Undocumented.*

### `agents__archive`

*Undocumented.*

### `agents__artifacts`

*Undocumented.*

### `agents__list_models`

*Undocumented.*

### `agents__run_is_terminal`

Prints true when the run status $1 is one a run never leaves, false while
the run is still going.

### `agents__poll`

Reads the run $3 on the agent $2 until it reaches a terminal status, sleeping
the options' poll_secs between reads, and prints that status. Gives up after
the options' budget_secs and fails; the run itself is left to the caller,
who may cancel it.

Usage: status="$(agents__poll "$options" "$agent_id" "$run_id")"

### `agents__result`

Prints the final reply of the run $3 on the agent $2, nothing while it has
none.

### `agents__review_urls`

Prints the URLs of the reviews the agent $2 opened on the run $3, as an
array; empty when it opened none.

## Private functions

- `__agents__fn`
- `__agents__missing_contract`
- `__agents__missing_fn`
- `__agents__dispatch`

