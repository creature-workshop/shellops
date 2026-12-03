#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
The watcher of a traced run. strace returns only when every process it
follows has exited, so a process that the command leaves running keeps the
run open. The watcher ends those processes when the command exits. Private
to lib/commands/traced.

  __commands__traced__watcher__start 48213
FRAGMENT

: <<'FUN'
Starts a watcher for the strace process <tracer> in the background, and
returns at once. The watcher is not a child of the caller and writes
nothing, so nothing waits for it.

args:
  $1  The pid of the strace process
FUN
__commands__traced__watcher__start() {
  ( __commands__traced__watcher__watch "$1" >/dev/null 2>&1 & )
}

: <<'FUN'
Checks the strace process <tracer> once a second until it exits. When the
command of the trace has exited, ends every process that strace still
follows.

args:
  $1  The pid of the strace process
FUN
__commands__traced__watcher__watch() {
  @true __commands__traced__watcher__watch__tracing
  while @is_true "$__commands__traced__watcher__watch__tracing"; do
    sleep 1
    __commands__traced__watcher__command_exited __commands__traced__watcher__watch__exited "$1"
    if @is_true "$__commands__traced__watcher__watch__exited"; then
      __commands__traced__watcher__end_followed "$1"
    fi
    __commands__traced__watcher__process_exists __commands__traced__watcher__watch__tracing "$1"
  done
}

: <<'FUN'
Writes true into the variable named first when the command that <tracer>
traces has exited and <tracer> still follows other processes, and false
otherwise. strace starts the command as its own child, so the command has
exited when none of the processes strace follows is a child of strace.

args:
  $1  The name of the variable that receives the result
  $2  The pid of the strace process
FUN
__commands__traced__watcher__command_exited() {
  __commands__traced__watcher__followed __commands__traced__watcher__command_exited__followed "$2"
  if ! @defined "$__commands__traced__watcher__command_exited__followed"; then
    @false "$1"
    return 0
  fi
  # shellcheck disable=SC2086  # the list is one status file per word
  @fails "$1" \
    grep -q "^PPid:[[:space:]]*$2\$" $__commands__traced__watcher__command_exited__followed \
    2>/dev/null
}

: <<'FUN'
Ends every process that <tracer> follows.

args:
  $1  The pid of the strace process
FUN
__commands__traced__watcher__end_followed() {
  __commands__traced__watcher__followed __commands__traced__watcher__end_followed__files "$1"
  for __commands__traced__watcher__end_followed__file in $__commands__traced__watcher__end_followed__files; do
    __commands__traced__watcher__end_followed__pid="${__commands__traced__watcher__end_followed__file#/proc/}"
    __commands__traced__watcher__end_followed__pid="${__commands__traced__watcher__end_followed__pid%/status}"
    kill -KILL "$__commands__traced__watcher__end_followed__pid" 2>/dev/null
  done
  return 0
}

: <<'FUN'
Writes the /proc status file of every process that <tracer> follows into
the variable named first, one per line. Writes nothing when <tracer> is not
a pid: a process that nothing traces reports a tracer of 0, and the watcher
must never end those.

  __commands__traced__watcher__followed files 48213
  ->  files=/proc/48290/status
            /proc/48301/status

args:
  $1  The name of the variable that receives the result
  $2  The pid of the strace process
FUN
__commands__traced__watcher__followed() {
  __commands__traced__watcher__is_pid __commands__traced__watcher__followed__valid "$2"
  if @is_false "$__commands__traced__watcher__followed__valid"; then
    @copy "$1" ""
    return 0
  fi
  @copy "$1" "$(grep -l "^TracerPid:[[:space:]]*$2\$" /proc/[0-9]*/status 2>/dev/null)"
}

: <<'FUN'
Writes true into the variable named first when <value> is a whole number
above 0, and false otherwise.

  __commands__traced__watcher__is_pid valid 48213  ->  valid=true
  __commands__traced__watcher__is_pid valid 0      ->  valid=false

args:
  $1  The name of the variable that receives the result
  $2  The value to check
FUN
__commands__traced__watcher__is_pid() {
  @succeeds "$1" [ "$2" -gt 0 ] 2>/dev/null
}

: <<'FUN'
Writes true into the variable named first when a process with the pid <pid>
exists, and false otherwise.

args:
  $1  The name of the variable that receives the result
  $2  The pid to check
FUN
__commands__traced__watcher__process_exists() {
  @succeeds "$1" kill -0 "$2" 2>/dev/null
}
