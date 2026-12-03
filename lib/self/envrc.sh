#!/bin/sh

: <<'MODULE'
The .envrc a consumer repository gets from init. A fresh repository is
copied from lib/self/envrc.template.sh: PROJ is assigned and then
exported, so shellcheck does not report SC2155, and the source line
waives SC1091 because the path is $PROJ. A repository that already has
an .envrc gets the source line appended when it is missing.
MODULE

# CONST: The line that sources shellops from a consumer's .envrc.
# shellcheck disable=SC2016  # the line is text a consumer's .envrc carries, unexpanded
__self__envrc__SOURCE='source "$PROJ/shell/.ops/.envrc"'

# CONST: The .envrc written into a fresh repository.
__self__envrc__TEMPLATE="$SHELLOPS_DIR/lib/self/envrc.template.sh"

: <<'FUN'
Writes the .envrc template to the path <envrc>.

Usage: __self__envrc__create <envrc>
FUN
__self__envrc__create() {
  cp "$__self__envrc__TEMPLATE" "$1"
  log "  Created .envrc"
}

: <<'FUN'
Appends the shellops source line to <envrc> when the file does not
already carry it.

Usage: __self__envrc__patch <envrc>
FUN
__self__envrc__patch() {
  if grep -qF "$__self__envrc__SOURCE" "$1"; then
    log "  .envrc already sources shellops"
    return 0
  fi

  printf '\n%s\n' "$__self__envrc__SOURCE" >> "$1"
  log "  Patched .envrc with shellops source"
}

: <<'PUB_FUN'
Creates <owner>/.envrc from the template, or appends the shellops source
line when the file exists without it.

Usage: self__envrc__ensure <owner>
PUB_FUN
self__envrc__ensure() {
  __self__envrc__ensure__envrc="$1/.envrc"

  if [ ! -f "$__self__envrc__ensure__envrc" ]; then
    __self__envrc__create "$__self__envrc__ensure__envrc"
    return 0
  fi

  __self__envrc__patch "$__self__envrc__ensure__envrc"
}
