#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/agents/cursor-cli/process.sh"

:<<'DOC'
The cursor-cli adaptor: the Cursor CLI run headless, here, in the process
that asked for it. Where the cursor adaptor sends a prompt to Cursor's cloud
and reads the run back over HTTP, this one starts the CLI over the checkout
it is standing in, so a pipeline job's own variables are the agent's
environment, the MCP config the checkout carries is what it reaches, and
the job log is the run log. An agent is a chat the CLI created, a run is one
headless invocation over it, and a followup resumes the chat. The block
options.schema.json beside this file defines names the executable, the
workspace and where state is kept.

Authored as the @agent.cursor-cli structural contract below:
agents_load_adaptor re-homes each inner role to cursor_cli_<role>, which
lib/agents/api.sh dispatches to as agents_<role>. The process side is
process.sh beside this file. Implements the contract lib/agents/base.sh
names.
DOC

:<<'DOC'
The cursor-cli adaptor as a structural contract; inner @-roles re-home to
cursor_cli_<role> on load, in the order lib/agents/base.sh lists them.
DOC
@agent.cursor-cli() {
  :<<'DOC'
Prints the environment variable that carries the Cursor CLI's key.
DOC
  @token_env_name() {
    printf 'CURSOR_API_KEY\n'
  }

  :<<'DOC'
Creates a chat for the run options $1, starts its first run over the prompt
$2, and prints what started: the chat as the agent, the run, and the output
file as the url.

  cursor_cli_run "$options" "Land the queue"
  ->  {"agent_id":"4c47...","run_id":"run-1","url":"/state/4c47.../run-1/out"}
DOC
  @run() {
    __cursor_cli__check_options "$1" || return 1
    __cursor_cli_run__key="$(__cursor_cli__require_key "$1")" || return 1
    __cursor_cli_run__agent="$(__cursor_cli__create_chat "$1" "$__cursor_cli_run__key" "$(@get "$1" '.name' '')")" || return 1
    __cursor_cli_run__run="$(__cursor_cli__next_run_id "$(__cursor_cli__agent_dir "$1" "$__cursor_cli_run__agent")")"
    __cursor_cli__start "$1" "$__cursor_cli_run__agent" "$__cursor_cli_run__run" "$2" "$__cursor_cli_run__key"
    @obj \
      '.agent_id' "$__cursor_cli_run__agent" \
      '.run_id'   "$__cursor_cli_run__run" \
      '.url'      "$(__cursor_cli__run_dir "$1" "$__cursor_cli_run__agent" "$__cursor_cli_run__run")/out"
  }

  :<<'DOC'
Starts a further run on the agent $2's chat with the prompt $3 and prints
its id.

  cursor_cli_followup "$options" 4c47... "Also close the ticket"  ->  {"run_id":"run-2"}
DOC
  @followup() {
    __cursor_cli__check_options "$1" || return 1
    __cursor_cli_followup__key="$(__cursor_cli__require_key "$1")" || return 1
    __cursor_cli_followup__run="$(__cursor_cli__next_run_id "$(__cursor_cli__agent_dir "$1" "$2")")"
    __cursor_cli__start "$1" "$2" "$__cursor_cli_followup__run" "$3" "$__cursor_cli_followup__key"
    @obj '.run_id' "$__cursor_cli_followup__run"
  }

  :<<'DOC'
Prints the record of the run $3 on the agent $2: its status, what the CLI
wrote as the result, the reviews that output names, the exit code once
recorded and where the output is. Fails when no such run was started.
DOC
  @get_run() {
    __cursor_cli_get_run__dir="$(__cursor_cli__run_dir "$1" "$2" "$3")"
    if [ ! -d "$__cursor_cli_get_run__dir" ]; then
      error "cursor-cli: no run $3 on agent $2 under $(__cursor_cli__state_dir "$1")"
      return 1
    fi
    __cursor_cli__record "$__cursor_cli_get_run__dir"
  }

  :<<'DOC'
Prints the agents the state holds, newest first, as an array of id, status,
latest run id and name; at most the options' list_limit, one hundred by
default.
DOC
  @list_agents() {
    __cursor_cli_list_agents__limit="$(@option "$1" 'list_limit' 100)"
    __cursor_cli_list_agents__agents="$(@arr)"
    for __cursor_cli_list_agents__id in $(__cursor_cli__agent_ids "$1" | sed "${__cursor_cli_list_agents__limit}q"); do
      __cursor_cli_list_agents__agents="$(@push "$__cursor_cli_list_agents__agents" "$(__cursor_cli__agent_record "$1" "$__cursor_cli_list_agents__id")")"
    done
    printf '%s\n' "$__cursor_cli_list_agents__agents"
  }

  :<<'DOC'
Prints the runs of the agent $2, newest first, as an array of records.
DOC
  @list_runs() {
    __cursor_cli_list_runs__dir="$(__cursor_cli__agent_dir "$1" "$2")"
    __cursor_cli_list_runs__runs="$(@arr)"
    for __cursor_cli_list_runs__id in $(__cursor_cli__run_ids "$__cursor_cli_list_runs__dir"); do
      __cursor_cli_list_runs__runs="$(@push "$__cursor_cli_list_runs__runs" "$(__cursor_cli__record "$__cursor_cli_list_runs__dir/$__cursor_cli_list_runs__id")")"
    done
    printf '%s\n' "$__cursor_cli_list_runs__runs"
  }

  :<<'DOC'
Ends the run $3 on the agent $2 and marks it cancelled, and prints its id.
DOC
  @cancel() {
    __cursor_cli__kill "$(__cursor_cli__run_dir "$1" "$2" "$3")"
    @obj '.id' "$3"
  }

  :<<'DOC'
Forgets the agent $2, its runs' state with it, and prints its id. A run
still going is ended first.
DOC
  @archive() {
    __cursor_cli_archive__dir="$(__cursor_cli__agent_dir "$1" "$2")"
    for __cursor_cli_archive__run in $(__cursor_cli__run_ids "$__cursor_cli_archive__dir"); do
      __cursor_cli__kill "$__cursor_cli_archive__dir/$__cursor_cli_archive__run"
    done
    rm -rf "$__cursor_cli_archive__dir"
    @obj '.id' "$2"
  }

  :<<'DOC'
Prints the files the agent $2's runs produced, as an array of path and
size: each run's output and errors.
DOC
  @artifacts() {
    __cursor_cli_artifacts__dir="$(__cursor_cli__agent_dir "$1" "$2")"
    __cursor_cli_artifacts__files="$(@arr)"
    for __cursor_cli_artifacts__run in $(__cursor_cli__run_ids "$__cursor_cli_artifacts__dir"); do
      __cursor_cli_artifacts__files="$(__cursor_cli__artifacts_onto "$__cursor_cli_artifacts__files" "$__cursor_cli_artifacts__dir/$__cursor_cli_artifacts__run")"
    done
    printf '%s\n' "$__cursor_cli_artifacts__files"
  }

  :<<'DOC'
Prints the models the CLI lists for the run options $1's key, as an array
of id; empty when the account has none.
DOC
  @list_models() {
    __cursor_cli_list_models__key="$(__cursor_cli__require_key "$1")" || return 1
    __cursor_cli__models "$1" "$__cursor_cli_list_models__key"
  }
}
