#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Processes on this host: whether one is still there to be signalled.
DOC

:<<'DOC'
Prints true when a process with pid $1 exists and this process may signal
it, false otherwise: gone, or another user's, which to a watcher is the same
as gone. Sends nothing; kill's null signal only asks.

  process__alive "$$"   -> true

args:
  $1  A process id
DOC
process__alive() {
  @succeeds kill -0 "$1" 2>/dev/null
}
