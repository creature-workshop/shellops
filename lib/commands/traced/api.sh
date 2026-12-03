#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/commands/traced/_watcher.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
A command run under strace. strace follows the command and every process
the command starts, and writes the system calls that the caller asks for to
a file. Where the kernel allows a seccomp filter, strace does not stop the
command for any other call, so a traced run costs little more than an
untraced one.

A run ends when its command exits. strace returns only when every process
it follows has exited, so a process that the command leaves running would
keep the run open. The bats per-test timer is an example: under bash 5.1 it
keeps running for the whole timeout after its test passes. A watcher
(lib/commands/traced/_watcher.sh) ends those processes when the command
exits. The trace has nothing that such a process does after that.

A run reads these options:

  record   The file to write the trace to.
  calls    The calls to record, as strace's trace expression. The default
           is every call.
  strings  How many characters of a string argument strace writes before
           it cuts the string short. The default is strace's own, 32.

  @wrap record trace.txt
  @wrap calls %file
  @obj options '.record' "$record" '.calls' "$calls"
  commands__traced__run "$options" bats test/string.api.bats
MODULE

: <<'CONST'
The strace flag that makes the kernel filter out the calls that the caller
did not ask for. strace fails with it on a kernel that has no seccomp
filter.
CONST
__commands__traced__FILTER_FLAG="--seccomp-bpf"

# CONST: The calls a run records when its options do not set calls.
__commands__traced__EVERY_CALL="all"

: <<'CONST'
The value a run passes to strace's -s when its options do not set strings.
It is strace's own default.
CONST
__commands__traced__DEFAULT_STRINGS=32

: <<'CONST'
The extra flags strace runs with on this host. __commands__traced__probe
sets it: to the filter flag when strace works with the filter, to nothing
when strace works only without it, and to the word none when the host
cannot trace.
CONST
__commands__traced__FLAGS=""

# CONST: Empty until __commands__traced__probe has run in this shell.
__commands__traced__PROBED=""

: <<'PUB_FUN'
Prints the programs a traced run needs on the PATH, as a struct array.

  commands__traced__needs  ->  ["strace"]
PUB_FUN
commands__traced__needs() {
  @arr __commands__traced__needs__out strace
  println "$__commands__traced__needs__out"
}

: <<'PUB_FUN'
Prints true when this host can trace a command, and false when it cannot.
A host cannot trace when strace is not on the PATH, or when the kernel or
the container does not allow ptrace.

  commands__traced__permitted  ->  true
PUB_FUN
commands__traced__permitted() {
  __commands__traced__probe
  @fails __commands__traced__permitted__out [ "$__commands__traced__FLAGS" = none ]
  println "$__commands__traced__permitted__out"
}

: <<'PUB_FUN'
Runs a command under strace, writes the trace to the file that the options
give, and returns the command's own status. It returns when the command
exits, and ends any process that the command left running. It fails with a
message when the host cannot trace.

  commands__traced__run "$options" bats test/string.api.bats

args:
  $1  The options ({record, calls, strings}; the module's doc says what each is)
  $@  The command and its arguments
PUB_FUN
commands__traced__run() {
  __commands__traced__run__options="$1"
  shift

  __commands__traced__probe
  if [ "$__commands__traced__FLAGS" = none ]; then
    error "commands/traced: this host cannot trace: strace is missing, or ptrace is not permitted here."
    return 1
  fi

  @get __commands__traced__run__record "$__commands__traced__run__options" '.record'
  @get __commands__traced__run__calls "$__commands__traced__run__options" '.calls' "$__commands__traced__EVERY_CALL"
  @get __commands__traced__run__strings "$__commands__traced__run__options" '.strings' "$__commands__traced__DEFAULT_STRINGS"

  if @defined "$__commands__traced__FLAGS"; then
    __commands__traced__strace_watched \
      "$__commands__traced__run__record" \
      "$__commands__traced__run__calls" \
      "$__commands__traced__run__strings" \
      "$__commands__traced__FLAGS" \
      -- \
      "$@"
  else
    __commands__traced__strace_watched \
      "$__commands__traced__run__record" \
      "$__commands__traced__run__calls" \
      "$__commands__traced__run__strings" \
      -- \
      "$@"
  fi
}

: <<'FUN'
Runs strace with a watcher that ends the run when the command exits, and
returns strace's status. The arguments are those of
__commands__traced__become_strace.
FUN
__commands__traced__strace_watched() {
  (
    __commands__traced__own_pid __commands__traced__strace_watched__pid
    __commands__traced__watcher__start "$__commands__traced__strace_watched__pid"
    __commands__traced__become_strace "$@"
  )
}

: <<'FUN'
Writes the pid of the calling process into the variable named first. In a
subshell, that is the pid of the subshell, where $$ is the pid of the shell
that started it. Writes nothing on a host that has no /proc.

  __commands__traced__own_pid pid  ->  pid=48213

args:
  $1  The name of the variable that receives the result
FUN
__commands__traced__own_pid() {
  __commands__traced__own_pid__pid=""
  __commands__traced__has_proc __commands__traced__own_pid__has_proc
  if @is_true "$__commands__traced__own_pid__has_proc"; then
    read -r __commands__traced__own_pid__pid _ < /proc/self/stat
  fi
  @copy "$1" "$__commands__traced__own_pid__pid"
}

: <<'FUN'
Writes true into the variable named first when this process can read its
own entry under /proc, and false otherwise.

args:
  $1  The name of the variable that receives the result
FUN
__commands__traced__has_proc() {
  @succeeds "$1" [ -r /proc/self/stat ]
}

: <<'FUN'
Works out which extra flags strace runs with on this host, and stores them
in __commands__traced__FLAGS. Only the first call in a shell does the work.
FUN
__commands__traced__probe() {
  if @defined "$__commands__traced__PROBED"; then
    return 0
  fi
  __commands__traced__PROBED=1

  if ! command -v strace >/dev/null 2>&1; then
    __commands__traced__FLAGS=none
    return 0
  fi
  __commands__traced__host_traces __commands__traced__probe__filtered "$__commands__traced__FILTER_FLAG"
  if @is_true "$__commands__traced__probe__filtered"; then
    __commands__traced__FLAGS="$__commands__traced__FILTER_FLAG"
    return 0
  fi
  __commands__traced__host_traces __commands__traced__probe__plain
  if @is_true "$__commands__traced__probe__plain"; then
    __commands__traced__FLAGS=""
    return 0
  fi
  __commands__traced__FLAGS=none
}

: <<'FUN'
Writes true into the variable named first when strace can trace a command
on this host with the given flags, and false otherwise.

  __commands__traced__host_traces filtered --seccomp-bpf  ->  filtered=true

args:
  $1  The name of the variable that receives the result
  $@  Extra strace flags
FUN
__commands__traced__host_traces() {
  __commands__traced__host_traces__out="$1"
  shift
  @succeeds "$__commands__traced__host_traces__out" \
    __commands__traced__trace_true "$@"
}

: <<'FUN'
Traces the true command with the given strace flags, and returns strace's
status. Discards the trace and prints nothing.

args:
  $@  Extra strace flags
FUN
__commands__traced__trace_true() {
  (
    __commands__traced__become_strace \
      /dev/null \
      "$__commands__traced__EVERY_CALL" \
      "$__commands__traced__DEFAULT_STRINGS" \
      "$@" \
      -- \
      true
  ) >/dev/null 2>&1
}

: <<'FUN'
Replaces the calling shell with strace, so call it in a subshell. strace
follows the command and every process it starts, records the calls <calls>,
and writes the trace to <file>. The trace has no lines for signals or for
a process that strace attaches to or that exits.

args:
  $1  The file to write the trace to
  $2  The calls to record, as strace's trace expression
  $3  How many characters of a string argument to write
  $@  Extra strace flags, then -- and the command
FUN
__commands__traced__become_strace() {
  __commands__traced__become_strace__out="$1"
  __commands__traced__become_strace__calls="$2"
  __commands__traced__become_strace__strings="$3"
  shift 3
  exec strace \
    -f \
    -qq \
    -e "trace=$__commands__traced__become_strace__calls" \
    -e signal=none \
    -s "$__commands__traced__become_strace__strings" \
    -o "$__commands__traced__become_strace__out" \
    "$@"
}
