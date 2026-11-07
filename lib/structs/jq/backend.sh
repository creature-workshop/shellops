#!/bin/sh

: <<'FRAGMENT'
The jq backend: the verbs run jq over JSON text, one process per verb.

api.sh imports this fragment when STRUCTS_BACKEND names jq, as it imports
awk/backend.sh and silt/backend.sh for theirs. The implementations are
api.sh's own, __structs__jq__<verb> beside the @<verb> each serves, and jq
is reached as the command it is, so this fragment defines nothing. Beside
it is the jq module library, the DEFS-ONLY files the verbs include.
FRAGMENT
