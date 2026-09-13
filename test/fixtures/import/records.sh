#!/bin/sh
# A library that records the shell flags and the DEBUG trap it was loaded under.
IMPORT_SEEN_FLAGS="$-"
IMPORT_SEEN_TRAP="$(trap -p DEBUG)"
