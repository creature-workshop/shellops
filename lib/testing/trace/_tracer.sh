#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Recording which files a command touches by watching its processes: the
command is run traced (lib/commands/traced/api.sh), and the trace has every
call that names a file, every connect and every fork. A trace ends when its
command exits. Private to lib/testing/trace.
FRAGMENT

: <<'CONST'
The calls the trace records: every call that takes a filename, the
connects, and the forks that let a child's working directory be placed.
CONST
__testing__trace__SYSCALLS="%file,connect,clone,clone3,fork,vfork"

: <<'CONST'
The longest string argument the trace has before it is cut, raised from
strace's 32 characters to a path's length so no test file is cut in an
execve's arguments and its runner can be told by it. A filename strace
writes whole regardless.
CONST
__testing__trace__STRING_LIMIT=4096

: <<'FUN'
Loads the command kind, on the first call only. The kind is loaded here,
and not when this file is imported, because every ops test command imports
this file and loading a plugin starts about a hundred processes. A caller
that asks __testing__trace__permitted in a command substitution calls this
first in its own shell, so that the substitution does not load the kind a
second time.
FUN
__testing__trace__load_commands() {
  command -v commands__run >/dev/null 2>&1 \
    || import "$SHELLOPS_DIR/lib/commands/api.sh"
}

: <<'FUN'
Prints true when this host can trace a command, false when it cannot: no
strace on the PATH, or a kernel or container that refuses ptrace.

Usage: if @is_true "$(__testing__trace__permitted)"; then ... fi
FUN
__testing__trace__permitted() {
  __testing__trace__load_commands || return 1
  commands__permitted traced
}

: <<'FUN'
Runs a command traced, writes the trace to a file, and returns the
command's own status. It returns when the command exits. It fails with a
message when the host cannot trace.

  __testing__trace__record trace.txt bats test/string.api.bats

args:
  $1  The file to write the trace to
  $@  The command and its arguments
FUN
__testing__trace__record() {
  __testing__trace__load_commands || return 1
  @wrap __testing__trace__record__out "$1"
  shift
  @wrap __testing__trace__record__calls "$__testing__trace__SYSCALLS"
  @wrap __testing__trace__record__strings "$__testing__trace__STRING_LIMIT"
  @obj __testing__trace__record__options \
    '.record' "$__testing__trace__record__out" \
    '.calls' "$__testing__trace__record__calls" \
    '.strings' "$__testing__trace__record__strings"
  commands__run traced "$__testing__trace__record__options" "$@"
}
