#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/agents/cursor/http.sh" \
  "$SHELLOPS_DIR/lib/agents/cursor/payloads.sh"

:<<'DOC'
The cursor adaptor: Cursor Cloud Agents, v1. An agent is durable and every
prompt is a run on it; a run's status, final reply and pushed branches are
read from the run. A run routes to Cursor's own machines, or to a pool or
machine the caller hosts, through the options' cursor.env block, which
options.schema.json beside this file defines.

Authored as the @agent.cursor structural contract below: agents_load_adaptor
re-homes each inner role to cursor_<role>, which lib/agents/api.sh
dispatches to as agents_<role>. The request side is http.sh beside this
file, the bodies and records payloads.sh. Implements the contract
lib/agents/base.sh names.

API reference: https://cursor.com/docs-static/cloud-agents-openapi.yaml
DOC

:<<'DOC'
The cursor adaptor as a structural contract; inner @-roles re-home to
cursor_<role> on load, in the order lib/agents/base.sh lists them.
DOC
@agent.cursor() {
  :<<'DOC'
Prints the environment variable that carries the Cursor API key.
DOC
  @token_env_name() {
    printf 'CURSOR_AGENT_API_KEY\n'
  }

  :<<'DOC'
Creates an agent from the run options $1 with the prompt $2, which enqueues
its first run, and prints what started.

  cursor_run "$options" "Add a README"
  ->  {"agent_id":"bc-...","run_id":"run-...","url":"https://cursor.com/agents/bc-..."}
DOC
  @run() {
    __cursor_payloads__check_options "$1" || return 1
    __cursor_run__opts="$(__cursor_http__write_opts "$1")" || return 1
    __cursor_run__body="$(__cursor_payloads__create_body "$1" "$2")"
    __cursor_run__result="$(http_post "$(__cursor_http__agents_url)" "$__cursor_run__body" "$__cursor_run__opts")" || return 1
    @obj \
      '.agent_id' "$(@get "$__cursor_run__result" '.agent.id')" \
      '.run_id'   "$(@get "$__cursor_run__result" '.run.id')" \
      '.url'      "$(@get "$__cursor_run__result" '.agent.url' '')"
  }

  :<<'DOC'
Starts a further run on the agent $2 with the prompt $3 and prints its id.

  cursor_followup "$options" bc-1 "Also add tests"  ->  {"run_id":"run-..."}
DOC
  @followup() {
    __cursor_payloads__check_options "$1" || return 1
    __cursor_followup__opts="$(__cursor_http__write_opts "$1")" || return 1
    __cursor_followup__body="$(@obj '.prompt.text' "$3")"
    __cursor_followup__result="$(http_post "$(__cursor_http__agent_url "$2" runs)" "$__cursor_followup__body" "$__cursor_followup__opts")" || return 1
    @obj '.run_id' "$(@get "$__cursor_followup__result" '.run.id')"
  }

  :<<'DOC'
Prints the run $3 on the agent $2 as the provider records it, with .reviews
added: the URLs of the reviews the agent opened from the branches it pushed,
so the record carries what the contract names.
DOC
  @get_run() {
    __cursor_get_run__opts="$(__cursor_http__read_opts "$1")" || return 1
    __cursor_get_run__record="$(http_get "$(__cursor_http__run_url "$2" "$3")" "$__cursor_get_run__opts")" || return 1
    @set "$__cursor_get_run__record" '.reviews' "$(__cursor_payloads__reviews "$__cursor_get_run__record")"
  }

  :<<'DOC'
Prints the caller's agents, newest first, as an array; archived ones left
out. At most the options' list_limit, one hundred by default.
DOC
  @list_agents() {
    __cursor_list_agents__opts="$(__cursor_http__read_opts "$1")" || return 1
    __cursor_list_agents__limit="$(@option "$1" 'list_limit' 100)"
    __cursor_list_agents__result="$(http_get "$(__cursor_http__agents_url)?limit=${__cursor_list_agents__limit}&includeArchived=false" "$__cursor_list_agents__opts")" || return 1
    @get "$__cursor_list_agents__result" '.items' "$(@arr)"
  }

  :<<'DOC'
Prints the runs of the agent $2, newest first, as an array.
DOC
  @list_runs() {
    __cursor_list_runs__opts="$(__cursor_http__read_opts "$1")" || return 1
    __cursor_list_runs__result="$(http_get "$(__cursor_http__agent_url "$2" runs)" "$__cursor_list_runs__opts")" || return 1
    @get "$__cursor_list_runs__result" '.items' "$(@arr)"
  }

  :<<'DOC'
Cancels the run $3 on the agent $2 and prints the id the provider
acknowledges.
DOC
  @cancel() {
    __cursor_cancel__opts="$(__cursor_http__write_opts "$1")" || return 1
    http_post "$(__cursor_http__run_url "$2" "$3" cancel)" "$(@obj)" "$__cursor_cancel__opts"
  }

  :<<'DOC'
Archives the agent $2, ending any work tied to it, and prints the id the
provider acknowledges.
DOC
  @archive() {
    __cursor_archive__opts="$(__cursor_http__write_opts "$1")" || return 1
    http_post "$(__cursor_http__agent_url "$2" archive)" "$(@obj)" "$__cursor_archive__opts"
  }

  :<<'DOC'
Prints the files the agent $2 produced, as an array of path, size and time.
DOC
  @artifacts() {
    __cursor_artifacts__opts="$(__cursor_http__read_opts "$1")" || return 1
    __cursor_artifacts__result="$(http_get "$(__cursor_http__agent_url "$2" artifacts)" "$__cursor_artifacts__opts")" || return 1
    @get "$__cursor_artifacts__result" '.items' "$(@arr)"
  }

  :<<'DOC'
Prints the models the provider accepts for a run, as the array the API
returns.
DOC
  @list_models() {
    __cursor_list_models__opts="$(__cursor_http__read_opts "$1")" || return 1
    __cursor_list_models__result="$(http_get "$(__cursor_http__models_url)" "$__cursor_list_models__opts")" || return 1
    @get "$__cursor_list_models__result" '.items' "$(@arr)"
  }
}
