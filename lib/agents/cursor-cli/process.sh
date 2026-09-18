#!/bin/sh

import "$SHELLOPS_DIR/lib/agents/headless/api.sh"

:<<'DOC'
What only the Cursor CLI needs: the context the headless base runs it under,
the chat an agent is, the headless command line a run takes, and the models
the account has.

The Cursor CLI is told which directory to work in rather than being started
in it, so a run's own working directory is the one the caller already had.
DOC

__cursor_cli__CONTEXT="$(headless__context cursor-cli CURSOR_API_KEY)"
__cursor_cli__HERE="."
__cursor_cli__NO_MODELS="No models"

:<<'DOC'
Prints the option $2 of the run options $1's cursor-cli block, or the default
$3 when the block leaves it out.

args:
  $1  The run options
  $2  The option's key
  $3  The default
DOC
__cursor_cli__option() {
  headless__option "$__cursor_cli__CONTEXT" "$1" "$2" "$3"
}

:<<'DOC'
Prints the Cursor CLI executable the run options $1 name, agent by default.
DOC
__cursor_cli__command() {
  __cursor_cli__option "$1" command agent
}

:<<'DOC'
Creates a chat through the CLI with the key $2 and prints its id, which is
the agent's; the agent's directory is created with the name $3 recorded in
it. Fails when the CLI cannot create one. The CLI reads stdin to its end before
it exits, so it is handed none: in a job, stdin is the script the runner feeds
the shell and never closes.

args:
  $1  The run options
  $2  The key
  $3  The agent's display name
DOC
__cursor_cli__create_chat() {
  __cursor_cli__create_chat__command="$(__cursor_cli__command "$1")"
  __cursor_cli__create_chat__id="$(CURSOR_API_KEY="$2" "$__cursor_cli__create_chat__command" create-chat </dev/null)" || {
    error "cursor-cli: $__cursor_cli__create_chat__command create-chat could not create a chat"
    return 1
  }
  __cursor_cli__create_chat__id="${__cursor_cli__create_chat__id%%[[:space:]]*}"
  if ! @defined "$__cursor_cli__create_chat__id"; then
    error "cursor-cli: $__cursor_cli__create_chat__command create-chat printed no chat id"
    return 1
  fi
  headless__new_agent "$__cursor_cli__CONTEXT" "$1" "$__cursor_cli__create_chat__id" "$3"
}

:<<'DOC'
Starts the run $3 on the agent $2 for the run options $1 with the prompt $4,
under the key $5: the CLI is started headless over the agent's chat in the
workspace, allowed to act when the options say so and on the model they name.
Prints nothing; the run directory is where its state appears.

args:
  $1  The run options
  $2  The agent id
  $3  The run id
  $4  The prompt
  $5  The key
DOC
__cursor_cli__start() {
  __cursor_cli__start__run="$(@obj \
    '.dir'    "$(headless__run_dir "$__cursor_cli__CONTEXT" "$1" "$2" "$3")" \
    '.prompt' "$4" \
    '.cwd'    "$__cursor_cli__HERE" \
    '.key'    "$5")"
  headless__start \
    "$__cursor_cli__CONTEXT" \
    "$__cursor_cli__start__run" \
    "$(__cursor_cli__argv "$1" "$2" "$4")"
}

:<<'DOC'
Prints the headless command line the run options $1 take over the chat $2
with the prompt $3, as an array: the CLI, the flags that make it answer
without a terminal, the chat it resumes, and the prompt last.

  __cursor_cli__argv "$options" chat-1 "Land the queue"
  ->  ["agent","-p","--trust","--output-format","text","--workspace","/src","--resume","chat-1","--force","Land the queue"]

args:
  $1  The run options
  $2  The chat the run resumes
  $3  The prompt
DOC
__cursor_cli__argv() {
  __cursor_cli__argv__command="$(__cursor_cli__command "$1")"
  __cursor_cli__argv__workspace="$(headless__workspace "$__cursor_cli__CONTEXT" "$1")"
  __cursor_cli__argv__args="$(@arr \
    "$(@wrap "$__cursor_cli__argv__command")" \
    -p --trust --output-format text \
    --workspace "$(@wrap "$__cursor_cli__argv__workspace")" \
    --resume "$(@wrap "$2")")"
  __cursor_cli__argv__args="$(__cursor_cli__with_force "$__cursor_cli__argv__args" "$1")"
  __cursor_cli__argv__args="$(headless__with_model "$__cursor_cli__argv__args" "$1")"
  @push "$__cursor_cli__argv__args" '.' "$(@wrap "$3")"
}

:<<'DOC'
Prints the argument list $1 with --force appended when the run options $2
leave the CLI free to act, which a headless run needs in order to do
anything.

args:
  $1  The arguments so far
  $2  The run options
DOC
__cursor_cli__with_force() {
  headless__with_switch "$1" "$__cursor_cli__CONTEXT" "$2" force --force
}

:<<'DOC'
Prints the models the CLI lists for the key $2 through the run options $1's
command, as an array of id; empty when the account has none, which the CLI
says in a sentence rather than an empty list.

args:
  $1  The run options
  $2  The key
DOC
__cursor_cli__models() {
  __cursor_cli__models__ids="$(@arr)"
  __cursor_cli__models__lines="$(CURSOR_API_KEY="$2" "$(__cursor_cli__command "$1")" models)" || return 1
  for __cursor_cli__models__line in $__cursor_cli__models__lines; do
    __cursor_cli__models__ids="$(@push "$__cursor_cli__models__ids" "$(@obj '.id' "$__cursor_cli__models__line")")"
  done
  case "$__cursor_cli__models__lines" in
    "$__cursor_cli__NO_MODELS"*) @arr ;;
    *) printf '%s\n' "$__cursor_cli__models__ids" ;;
  esac
}
