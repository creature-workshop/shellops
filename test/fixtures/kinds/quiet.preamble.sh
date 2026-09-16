#!/usr/bin/env bash
# The preamble a subprocess-count test sources: the kinds module, the
# interpreter that loads a plugin's contract, and one plugin of a kind
# nothing else declares, so what runs after it is the registry alone.

. "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/kinds/api.sh"
import "$SHELLOPS_DIR/interpreter/api.sh"

@widget.quiet() {
  @run() { :; }
}
