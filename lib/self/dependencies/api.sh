#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/self/lock/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
The dependencies section of the lock, .ops/lock. It records what ops
install derived from the declarations under .ops/config (ADR 000050), in
two maps. dependencies.git has every git repository the resolver reached,
at the commit it chose. dependencies.tools has the tools by channel, at
the version installed. ops install writes both maps through this module.
The resolver reads dependencies.git from a dependency's own lock, through
this module, when it walks the graph. The boot also reads
dependencies.git, in awk before the structs library has loaded, so the
boot does not go through this module.

  self__dependencies__git /repo
    ->  {"strata":{"commit":"73e6...","scope":"run-time"}}
MODULE

# CONST: The section of the lock the resolved graph sits under.
__self__dependencies__SECTION='dependencies'

# CONST: The jq that turns a resolver's registry into the tools map.
__self__dependencies__TOOLS_JQ="$SHELLOPS_DIR/lib/self/dependencies/tools.jq"

: <<'PUB_FUN'
Prints the git dependencies that the lock of <root> records, the map
under dependencies.git, or the empty map when the lock records none. The
map has one entry per git repository the resolver reached, keyed by the
repository's name. Each entry has commit, the commit the resolver chose,
and scope, run-time or dev-time. An entry also has repository, the
repository it was declared as, when the declaration named one. When the
tree was pinned as a submodule of another dependency, the entry has via,
the name of that dependency, and mount, the path it is mounted at
(ADR 000050).

  self__dependencies__git /repo
    ->  {"strata":{"commit":"73e6...","scope":"run-time"},
         "shell-logs":{"commit":"7f3d...","scope":"run-time","repository":"../shell-logs.git","via":"strata","mount":"shell/.logs"}}

args:
  $1  The repository's root; $PROJ when omitted
PUB_FUN
self__dependencies__git() {
  @get "$(self__lock__get_section "$__self__dependencies__SECTION" "${1:-}")" '.git' "$(@obj)"
}

: <<'PUB_FUN'
Replaces the map under dependencies.git in the lock of <root> with <git>
and writes the lock. Everything else in the lock is kept, including
dependencies.tools. ops install calls this with what the resolver
derived.

args:
  $1  The git dependencies, as a struct: {<name>: {commit, scope, ...}}
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__dependencies__set_git() {
  __self__dependencies__set_git__section="$(self__lock__get_section "$__self__dependencies__SECTION" "${2:-}")"
  __self__dependencies__set_git__section="$(@set "$__self__dependencies__set_git__section" '.git' "$1")"
  self__lock__set_section "$__self__dependencies__SECTION" "$__self__dependencies__set_git__section" "${2:-}"
}

: <<'PUB_FUN'
Replaces the map under dependencies.tools in the lock of <root> with
<tools> and writes the lock. Everything else in the lock is kept,
including dependencies.git. ops install calls this with the map that
self__dependencies__tools_of_registry made from the resolver's registry.

args:
  $1  The tools by channel, as a struct: {<channel>: {<tool>: {version, ...}}}
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__dependencies__set_tools() {
  __self__dependencies__set_tools__section="$(self__lock__get_section "$__self__dependencies__SECTION" "${2:-}")"
  __self__dependencies__set_tools__section="$(@set "$__self__dependencies__set_tools__section" '.tools' "$1")"
  self__lock__set_section "$__self__dependencies__SECTION" "$__self__dependencies__set_tools__section" "${2:-}"
}

: <<'PUB_FUN'
Converts a resolver's registry into the tools map the lock keeps under
dependencies.tools. The registry has one entry per tool, and each entry
names its channel. The result groups the entries by channel: the channel
is the outer key and the tool's name is the inner key. Each entry keeps
its version and the other facts about the tool. It loses the channel
field, the directory the declaration was read from, and the paths of its
installer and uninstaller scripts, because those describe one checkout and
not the tool. The git channel's entries are left out, because the lock
records them under dependencies.git.

  self__dependencies__tools_of_registry \
    '{"jq": {"channel": "system", "version": "1.6", "origin_dir": "/repo"}}'
    ->  {"system": {"jq": {"version": "1.6"}}}

args:
  $1  The resolver's registry: {<tool>: {channel, version, origin_dir, ...}}
PUB_FUN
self__dependencies__tools_of_registry() {
  @jq "$__self__dependencies__TOOLS_JQ" "$1"
}
