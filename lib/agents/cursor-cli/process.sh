#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
The process side of the cursor-cli adaptor: where a run's state lives on
disk, how the Cursor CLI is started for it, and how its record is read back.

An agent is a chat the CLI creates, so a followup resumes the same
conversation; a run is one headless invocation over it, kept under the state
directory as <agent>/<run>/ with the prompt, the CLI's output and errors, the
pid of the process and, once it ends, its exit code. A cancel kills the
process group and leaves a marker, so the record says CANCELLED and never
ERROR for a run the caller stopped.
DOC

__cursor_cli__OPTIONS_SCHEMA="$SHELLOPS_DIR/lib/agents/cursor-cli/options.schema.json"
__cursor_cli__RECORDED="$SHELLOPS_DIR/lib/agents/cursor-cli/recorded"
__cursor_cli__REVIEW_URL="https?://[^[:space:]<>\"')]*/(-/merge_requests|pull)/[0-9]+"
__cursor_cli__NO_MODELS="No models"

:<<'DOC'
Checks the cursor-cli block of the run options $1 against the adaptor's
options schema, failing on a key cursor-cli does not understand rather than
dropping it.
DOC
__cursor_cli__check_options() {
  __cursor_cli__check_options__block="$(@get "$1" '."cursor-cli"' "$(@obj)")"
  if ! @validate "$__cursor_cli__check_options__block" "$__cursor_cli__OPTIONS_SCHEMA" >/dev/null; then
    error "cursor-cli: the options' .cursor-cli block does not fit $__cursor_cli__OPTIONS_SCHEMA"
    return 1
  fi
}

:<<'DOC'
Prints the option <key> of the run options $1's cursor-cli block, or the
default $3 when the block leaves it out.

Usage: __cursor_cli__option <options> <key> <default>
DOC
__cursor_cli__option() {
  @get "$1" ".\"cursor-cli\".$2" "$3"
}

:<<'DOC'
Prints the Cursor CLI executable the run options $1 name, agent by default.
DOC
__cursor_cli__command() {
  __cursor_cli__option "$1" command agent
}

:<<'DOC'
Prints the directory runs keep their state under for the run options $1:
the block's state_dir, else .ops/cache/agents/cursor-cli under the project.
DOC
__cursor_cli__state_dir() {
  __cursor_cli__option "$1" state_dir "${PROJ:-$PWD}/.ops/cache/agents/cursor-cli"
}

:<<'DOC'
Prints the directory the CLI works in for the run options $1: the block's
workspace, else the options' repo when it is a directory on this machine,
else the working directory. A repository URL means nothing to a process that
runs where the checkout already is.
DOC
__cursor_cli__workspace() {
  __cursor_cli__workspace__dir="$(__cursor_cli__option "$1" workspace '')"
  if @defined "$__cursor_cli__workspace__dir"; then
    printf '%s\n' "$__cursor_cli__workspace__dir"
    return 0
  fi
  __cursor_cli__workspace__repo="$(@get "$1" '.repo' '')"
  if [ -d "$__cursor_cli__workspace__repo" ]; then
    printf '%s\n' "$__cursor_cli__workspace__repo"
  else
    printf '%s\n' "$PWD"
  fi
}

:<<'DOC'
Prints the key the run options $1 carry. Fails, naming the variable, when
they carry none: the CLI would stop to ask for a login that nobody is there
to give.
DOC
__cursor_cli__require_key() {
  __cursor_cli__require_key__key="$(@get "$1" '.api_key' '')"
  if ! @defined "$__cursor_cli__require_key__key"; then
    error "cursor-cli: no key in the options; set CURSOR_API_KEY"
    return 1
  fi
  printf '%s\n' "$__cursor_cli__require_key__key"
}

:<<'DOC'
Prints the directory of the agent $2 under the run options $1's state.
DOC
__cursor_cli__agent_dir() {
  printf '%s/%s\n' "$(__cursor_cli__state_dir "$1")" "$2"
}

:<<'DOC'
Prints the directory of the run $3 on the agent $2 under the run options
$1's state.
DOC
__cursor_cli__run_dir() {
  printf '%s/%s/%s\n' "$(__cursor_cli__state_dir "$1")" "$2" "$3"
}

:<<'DOC'
Creates a chat through the CLI with the key $2 and prints its id, which is
the agent's; the agent's directory is created with the name $3 recorded in
it. Fails when the CLI cannot create one.

Usage: __cursor_cli__create_chat <options> <key> <name>
DOC
__cursor_cli__create_chat() {
  __cursor_cli__create_chat__command="$(__cursor_cli__command "$1")"
  __cursor_cli__create_chat__id="$(CURSOR_API_KEY="$2" "$__cursor_cli__create_chat__command" create-chat)" || {
    error "cursor-cli: $__cursor_cli__create_chat__command create-chat could not create a chat"
    return 1
  }
  __cursor_cli__create_chat__id="${__cursor_cli__create_chat__id%%[[:space:]]*}"
  if ! @defined "$__cursor_cli__create_chat__id"; then
    error "cursor-cli: $__cursor_cli__create_chat__command create-chat printed no chat id"
    return 1
  fi
  __cursor_cli__create_chat__dir="$(__cursor_cli__agent_dir "$1" "$__cursor_cli__create_chat__id")"
  mkdir -p "$__cursor_cli__create_chat__dir"
  printf '%s\n' "$3" > "$__cursor_cli__create_chat__dir/name"
  printf '%s\n' "$__cursor_cli__create_chat__id"
}

:<<'DOC'
Prints the id the next run on the agent directory $1 takes: run-<n>, one
past the runs already there.

  __cursor_cli__next_run_id /state/chat-1  ->  run-3
DOC
__cursor_cli__next_run_id() {
  __cursor_cli__next_run_id__count="$(__cursor_cli__run_ids "$1" | wc -l | tr -d ' ')"
  printf 'run-%s\n' "$(( __cursor_cli__next_run_id__count + 1 ))"
}

:<<'DOC'
Prints the run ids under the agent directory $1, one per line, newest
first; nothing when it holds none or does not exist.
DOC
__cursor_cli__run_ids() {
  if [ ! -d "$1" ]; then
    return 0
  fi
  find "$1" -mindepth 1 -maxdepth 1 -type d -name 'run-*' \
    | sed 's#.*/##' \
    | sort -t - -k 2,2nr
}

:<<'DOC'
Prints the agent ids under the run options $1's state, one per line, newest
first; nothing when there are none.
DOC
__cursor_cli__agent_ids() {
  __cursor_cli__agent_ids__dir="$(__cursor_cli__state_dir "$1")"
  if [ ! -d "$__cursor_cli__agent_ids__dir" ]; then
    return 0
  fi
  ls -1t "$__cursor_cli__agent_ids__dir"
}

:<<'DOC'
Starts the run $3 on the agent $2 for the run options $1 with the prompt
$4, under the key $5: the prompt is kept beside the run and the CLI is
started headless over the agent's chat in the workspace, allowed to act
when the options say so and on the model they name. Prints nothing; the run
directory is where its state appears.

Usage: __cursor_cli__start <options> <agent> <run> <prompt> <key>
DOC
__cursor_cli__start() {
  __cursor_cli__start__dir="$(__cursor_cli__run_dir "$1" "$2" "$3")"
  mkdir -p "$__cursor_cli__start__dir"
  printf '%s\n' "$4" > "$__cursor_cli__start__dir/prompt"

  set -- "$1" "$2" "$3" "$4" "$5" \
    "$(__cursor_cli__command "$1")" -p --trust --output-format text \
    --workspace "$(__cursor_cli__workspace "$1")" \
    --resume "$2"
  if @is_true "$(__cursor_cli__option "$1" force true)"; then
    set -- "$@" --force
  fi
  __cursor_cli__start__model="$(@get "$1" '.model' '')"
  if @defined "$__cursor_cli__start__model"; then
    set -- "$@" --model "$__cursor_cli__start__model"
  fi
  set -- "$@" "$4"

  __cursor_cli__start__key="$5"
  shift 5
  __cursor_cli__spawn "$__cursor_cli__start__dir" "$__cursor_cli__start__key" "$@"
}

:<<'DOC'
Runs the command after the key $2 in the background under the recorder,
with the run directory $1 as its state and the key in its environment,
detached from this shell's session where setsid allows so a cancel can end
the whole process group. Writes the pid the recorder overwrites with its own
the moment it starts.

Usage: __cursor_cli__spawn <run_dir> <key> <command> [args...]
DOC
__cursor_cli__spawn() {
  __cursor_cli__spawn__dir="$1"
  __cursor_cli__spawn__key="$2"
  shift 2
  if command -v setsid >/dev/null 2>&1; then
    CURSOR_API_KEY="$__cursor_cli__spawn__key" setsid "$__cursor_cli__RECORDED" "$__cursor_cli__spawn__dir" "$@" </dev/null >/dev/null 2>&1 &
  else
    CURSOR_API_KEY="$__cursor_cli__spawn__key" "$__cursor_cli__RECORDED" "$__cursor_cli__spawn__dir" "$@" </dev/null >/dev/null 2>&1 &
  fi
  printf '%s\n' "$!" > "$__cursor_cli__spawn__dir/pid"
}

:<<'DOC'
Prints the pid recorded for the run directory $1, nothing when none is.
DOC
__cursor_cli__pid() {
  if [ -f "$1/pid" ]; then
    tr -d '[:space:]' < "$1/pid"
  fi
}

:<<'DOC'
Prints true when a process with the pid $1 is running, false otherwise.
DOC
__cursor_cli__alive() {
  @succeeds kill -0 "$1" 2>/dev/null
}

:<<'DOC'
Prints the status of the run directory $1 in the contract's vocabulary:
CANCELLED once a cancel marked it, else FINISHED or ERROR by the recorded
exit code, else RUNNING while the process lives, ERROR when it died without
recording an exit, and CREATING before it was started.

  __cursor_cli__status /state/chat-1/run-1  ->  RUNNING
DOC
__cursor_cli__status() {
  if [ -f "$1/cancelled" ]; then
    printf 'CANCELLED\n'
  elif [ -f "$1/exit" ]; then
    __cursor_cli__exit_status "$1"
  else
    __cursor_cli__live_status "$1"
  fi
}

:<<'DOC'
Prints FINISHED when the run directory $1 recorded a zero exit code, ERROR
otherwise.
DOC
__cursor_cli__exit_status() {
  if [ "$(tr -d '[:space:]' < "$1/exit")" = 0 ]; then
    printf 'FINISHED\n'
  else
    printf 'ERROR\n'
  fi
}

:<<'DOC'
Prints the status of the run directory $1 that recorded no exit: RUNNING
while its process lives, ERROR when it had one that died, CREATING when it
was never started.
DOC
__cursor_cli__live_status() {
  __cursor_cli__live_status__pid="$(__cursor_cli__pid "$1")"
  if ! @defined "$__cursor_cli__live_status__pid"; then
    printf 'CREATING\n'
  elif @is_true "$(__cursor_cli__alive "$__cursor_cli__live_status__pid")"; then
    printf 'RUNNING\n'
  else
    printf 'ERROR\n'
  fi
}

:<<'DOC'
Prints what the CLI wrote for the run directory $1, nothing before it wrote
anything.
DOC
__cursor_cli__result() {
  if [ -f "$1/out" ]; then
    cat "$1/out"
  fi
}

:<<'DOC'
Prints the review URLs the run directory $1's output mentions, as an array
without repeats: the merge requests and pull requests the agent opened or
named. Empty when it mentions none.
DOC
__cursor_cli__reviews() {
  __cursor_cli__reviews__urls="$(@arr)"
  if [ ! -f "$1/out" ]; then
    printf '%s\n' "$__cursor_cli__reviews__urls"
    return 0
  fi
  while read -r __cursor_cli__reviews__url; do
    __cursor_cli__reviews__urls="$(@push "$__cursor_cli__reviews__urls" "$(@wrap "$__cursor_cli__reviews__url")")"
  done <<EOF
$(grep -oE "$__cursor_cli__REVIEW_URL" "$1/out" | sort -u)
EOF
  __cursor_cli__reviews__urls="$(@filter "$__cursor_cli__reviews__urls" '. != ""')"
  printf '%s\n' "$__cursor_cli__reviews__urls"
}

:<<'DOC'
Prints the record of the run directory $1 in the contract's shape: its id,
status, result and reviews, with the exit code once recorded and where the
output is.
DOC
__cursor_cli__record() {
  __cursor_cli__record__exit=''
  if [ -f "$1/exit" ]; then
    __cursor_cli__record__exit="$(tr -d '[:space:]' < "$1/exit")"
  fi
  @obj \
    '.id'        "${1##*/}" \
    '.status'    "$(__cursor_cli__status "$1")" \
    '.result'    "$(__cursor_cli__result "$1")" \
    '.reviews'   "$(__cursor_cli__reviews "$1")" \
    '.exit_code' "$__cursor_cli__record__exit" \
    '.log'       "$1/out"
}

:<<'DOC'
Ends the run directory $1's process and everything it started, and marks
the run cancelled so its record says so. Quiet when nothing is running.
DOC
__cursor_cli__kill() {
  __cursor_cli__kill__pid="$(__cursor_cli__pid "$1")"
  if @defined "$__cursor_cli__kill__pid"; then
    kill -TERM -- "-$__cursor_cli__kill__pid" 2>/dev/null || true
    kill -TERM "$__cursor_cli__kill__pid" 2>/dev/null || true
  fi
  : > "$1/cancelled"
}

:<<'DOC'
Prints the record of the agent $2 under the run options $1 in the shape the
listing actions read: its id, the status of its latest run, that run's id,
and its name. An agent with no run yet is CREATING.
DOC
__cursor_cli__agent_record() {
  __cursor_cli__agent_record__dir="$(__cursor_cli__agent_dir "$1" "$2")"
  __cursor_cli__agent_record__latest="$(__cursor_cli__run_ids "$__cursor_cli__agent_record__dir" | head -n 1)"
  __cursor_cli__agent_record__status=CREATING
  if @defined "$__cursor_cli__agent_record__latest"; then
    __cursor_cli__agent_record__status="$(__cursor_cli__status "$__cursor_cli__agent_record__dir/$__cursor_cli__agent_record__latest")"
  fi
  __cursor_cli__agent_record__name=''
  if [ -f "$__cursor_cli__agent_record__dir/name" ]; then
    __cursor_cli__agent_record__name="$(cat "$__cursor_cli__agent_record__dir/name")"
  fi
  @obj \
    '.id'          "$2" \
    '.status'      "$__cursor_cli__agent_record__status" \
    '.latestRunId' "$__cursor_cli__agent_record__latest" \
    '.name'        "$__cursor_cli__agent_record__name"
}

:<<'DOC'
Prints the array $1 with the files the run directory $2 holds as artifacts
pushed onto it, each a path and a size: the output and the errors, once
each exists.

Usage: __cursor_cli__artifacts_onto <array> <run_dir>
DOC
__cursor_cli__artifacts_onto() {
  __cursor_cli__artifacts_onto__files="$1"
  for __cursor_cli__artifacts_onto__name in out err; do
    __cursor_cli__artifacts_onto__path="$2/$__cursor_cli__artifacts_onto__name"
    if [ -f "$__cursor_cli__artifacts_onto__path" ]; then
      __cursor_cli__artifacts_onto__files="$(@push "$__cursor_cli__artifacts_onto__files" "$(@obj \
        '.path' "$__cursor_cli__artifacts_onto__path" \
        '.size' "$(wc -c < "$__cursor_cli__artifacts_onto__path" | tr -d ' ')")")"
    fi
  done
  printf '%s\n' "$__cursor_cli__artifacts_onto__files"
}

:<<'DOC'
Prints the models the CLI lists for the key $2 through the run options $1's
command, as an array of id; empty when the account has none, which the CLI
says in a sentence rather than an empty list.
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
