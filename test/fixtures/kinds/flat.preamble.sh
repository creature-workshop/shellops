#!/usr/bin/env bash
# The preamble a subprocess-count test sources: the kinds module and one
# plain-function plugin of a kind nothing else declares, so what runs after it
# is the load and the call alone.

. "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/kinds/api.sh"

@gadget.still() {
  still_run() { :; }
}
