#!/bin/sh

: <<'DOC'
The trace: which files a test touches, watched at the process level rather
than read from its source, so the answer holds in any language.

  _tracer.sh        runs a command under strace and records what it called
  _observation.sh   reads a trace back as the files, programs and addresses
                    the command touched
DOC

import \
  "$SHELLOPS_DIR/lib/testing/trace/_tracer.sh" \
  "$SHELLOPS_DIR/lib/testing/trace/_observation.sh"
