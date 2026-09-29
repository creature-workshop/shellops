#!/bin/sh
# Stands in for any command: appends its arguments, as one line, to a file
# named after the command with ".calls" added, beside the stub, and succeeds.
printf '%s\n' "$*" >> "$0.calls"
