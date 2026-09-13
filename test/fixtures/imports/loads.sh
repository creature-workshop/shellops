#!/bin/sh

. lib/one.sh
source \
  lib/two.sh \
  "$ROOT/lib/three.sh"
import "${ROOT}/lib/four.sh" lib/five.sh >/dev/null 2>&1
command -v six >/dev/null 2>&1 || . lib/six.sh

: <<'DOC'
Loads written where the shell never runs them:

  . lib/in-a-doc.sh
DOC
# . lib/in-a-comment.sh
printf '%s\n' ". lib/in-a-string.sh"
echo done # source lib/after-a-command.sh
