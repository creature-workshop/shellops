#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Starting a headless run's process and reading it back: the CLI goes into the
background under the recorder beside this file, detached where the system
allows it, and what the run directory holds afterwards says whether it is
still going, finished, failed or was stopped.
DOC

__headless__RECORDED="$SHELLOPS_DIR/lib/agents/headless/recorded"

:<<'DOC'
Starts the CLI over the run, keeping the prompt beside it: the run directory
is made, the prompt written into it, and the arguments $3 run in the
background with the key in the environment. Prints nothing; the run directory
is where the run's state appears.

args:
  $1  The adaptor's context
  $2  The run ({dir, prompt, cwd, key})
  $3  The command and its arguments, as an array
DOC
headless__start() {
  __headless__start__dir="$(@get "$2" '.dir')"
  mkdir -p "$__headless__start__dir"
  printf '%s\n' "$(@get "$2" '.prompt')" > "$__headless__start__dir/prompt"
  @apply __headless__spawn "$1" "$2" "$3"
}

:<<'DOC'
Runs the command given after the run in the background under the recorder,
with the run directory as its state, the adaptor's key variable carrying the
key, and the run's own working directory for the command. Detaches from this
shell's session where setsid allows, so a cancel can end the whole process
group. Writes the pid the recorder overwrites with its own the moment it
starts.

args:
  $1  The adaptor's context
  $2  The run ({dir, prompt, cwd, key})
  $3+ The command and its arguments
DOC
__headless__spawn() {
  __headless__spawn__dir="$(@get "$2" '.dir')"
  __headless__spawn__cwd="$(@get "$2" '.cwd')"
  __headless__spawn__key="$(@get "$1" '.token_env')=$(@get "$2" '.key')"
  shift 2
  set -- "$__headless__RECORDED" "$__headless__spawn__dir" "$__headless__spawn__cwd" "$@"
  if command -v setsid >/dev/null 2>&1; then
    set -- setsid "$@"
  fi
  env "$__headless__spawn__key" "$@" </dev/null >/dev/null 2>&1 &
  printf '%s\n' "$!" > "$__headless__spawn__dir/pid"
}

:<<'DOC'
Prints the pid recorded for the run directory $1, nothing when none is.
DOC
__headless__pid() {
  if [ -f "$1/pid" ]; then
    tr -d '[:space:]' < "$1/pid"
  fi
}

:<<'DOC'
Prints true when a process with the pid $1 is running, false otherwise.
DOC
__headless__alive() {
  @succeeds kill -0 "$1" 2>/dev/null
}

:<<'DOC'
Prints the status of the run directory $1 in the contract's vocabulary:
CANCELLED once a cancel marked it, else FINISHED or ERROR by the recorded
exit code, else RUNNING while the process lives, ERROR when it died without
recording an exit, and CREATING before it was started.

  __headless__status /state/chat-1/run-1  ->  RUNNING
DOC
__headless__status() {
  if [ -f "$1/cancelled" ]; then
    printf 'CANCELLED\n'
  elif [ -f "$1/exit" ]; then
    __headless__exit_status "$1"
  else
    __headless__live_status "$1"
  fi
}

:<<'DOC'
Prints FINISHED when the run directory $1 recorded a zero exit code, ERROR
otherwise.
DOC
__headless__exit_status() {
  if [ "$(__headless__exit_code "$1")" = 0 ]; then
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
__headless__live_status() {
  __headless__live_status__pid="$(__headless__pid "$1")"
  if ! @defined "$__headless__live_status__pid"; then
    printf 'CREATING\n'
  elif @is_true "$(__headless__alive "$__headless__live_status__pid")"; then
    printf 'RUNNING\n'
  else
    printf 'ERROR\n'
  fi
}

:<<'DOC'
Prints the exit code the run directory $1 recorded, nothing before it
recorded one.
DOC
__headless__exit_code() {
  if [ -f "$1/exit" ]; then
    tr -d '[:space:]' < "$1/exit"
  fi
}

:<<'DOC'
Ends the run directory $1's process and everything it started, and marks the
run cancelled so its record says so. Quiet when nothing is running.
DOC
__headless__kill() {
  __headless__kill__pid="$(__headless__pid "$1")"
  if @defined "$__headless__kill__pid"; then
    kill -TERM -- "-$__headless__kill__pid" 2>/dev/null || true
    kill -TERM "$__headless__kill__pid" 2>/dev/null || true
  fi
  : > "$1/cancelled"
}
