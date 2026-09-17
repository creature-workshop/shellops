#!/bin/sh
set -u

: <<'DOC'
A stand-in for any headless CLI, for the headless base's suite. Prints the
directory it was started in, the key it was handed under the example
adaptor's variable, and its own arguments, then exits HEADLESS_STUB_EXIT.
DOC

pwd
printf '%s\n' "${EXAMPLE_API_KEY:-}"
printf '%s\n' "$*"
exit "${HEADLESS_STUB_EXIT:-0}"
