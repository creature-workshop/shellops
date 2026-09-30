#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
The lock, .ops/lock: what the resolver derives from the declarations under
.ops/config, and the one derived file a repository tracks (ADR 000049, and
ADR.21@global for what every repository carries). Nobody edits it by hand.
It has two keys that are never one map: dependencies, the resolved graph,
and features, the health report of the repository's own features. Beside
them sit the seeds the owner's Strata ids are drawn from (ADR 000035).

Its shape is fixed so that a boot reads what it needs with no JSON reader:
pretty JSON, two spaces to a level, every top-level scalar on a line of its
own. self__lock__seed reads a seed that way, in plain shell, before the
structs library has loaded.

  {
    "seed_doc": 335499942,
    "seed_line": 2931084477,
    "dependencies": { "tools": { "system": { "jq": { "version": "1.6" } } } },
    "features": {}
  }

  self__lock__seed doc /p   ->  335499942
MODULE

# CONST: The lock's path under a repository.
__self__lock__FILE='.ops/lock'

: <<'PUB_FUN'
Prints the path of the lock of the repository <root>, whether or not the
file exists.

  self__lock__path /p   ->  /p/.ops/lock

args:
  $1  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__path() {
  printf '%s/%s\n' "${1:-$PROJ}" "$__self__lock__FILE"
}

: <<'PUB_FUN'
Prints true when the repository <root> has a lock, false otherwise.

args:
  $1  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__present() {
  if [ -f "$(self__lock__path "${1:-}")" ]; then
    @true
  else
    @false
  fi
}

: <<'PUB_FUN'
Prints the lock of the repository <root> as a struct, or the empty lock,
with no seeds and empty dependencies and features, when the repository has
none yet. A writer reads this, changes one part, and writes the whole back.

args:
  $1  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__read() {
  __self__lock__read__file="$(self__lock__path "${1:-}")"
  if [ -f "$__self__lock__read__file" ]; then
    cat "$__self__lock__read__file"
  else
    self__lock__empty
  fi
}

: <<'PUB_FUN'
Prints the empty lock: no seeds, and empty dependencies and features.

  self__lock__empty   ->  {"dependencies":{},"features":{}}
PUB_FUN
self__lock__empty() {
  @obj '.dependencies' "$(@obj)" '.features' "$(@obj)"
}

: <<'PUB_FUN'
Writes the lock <lock> for the repository <root>, in the fixed shape: the
seeds first when the lock has them, then dependencies, then features,
pretty-printed. Writes a fresh file and moves it into place, so no reader
meets a half-written lock, and leaves a lock that already reads so
untouched.

args:
  $1  The lock, as a struct
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__write() {
  __self__lock__write__file="$(self__lock__path "${2:-}")"
  __self__lock__write__fresh="$__self__lock__write__file.$$"
  mkdir -p "$(dirname "$__self__lock__write__file")"
  @dump "$(__self__lock__canonical "$1")" > "$__self__lock__write__fresh"
  if [ -f "$__self__lock__write__file" ] && cmp -s "$__self__lock__write__fresh" "$__self__lock__write__file"; then
    rm -f "$__self__lock__write__fresh"
    return 0
  fi
  mv "$__self__lock__write__fresh" "$__self__lock__write__file"
}

: <<'PUB_FUN'
Prints the seed <which>, doc or line, that the lock of the repository
<root> carries, or nothing when the repository has no lock or the lock
carries no such seed. Reads the lock's own line in plain shell, so a
caller that runs before the structs library loads can ask.

  self__lock__seed doc /p   ->  335499942

args:
  $1  Which seed: doc or line
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__seed() {
  __self__lock__seed__file="$(self__lock__path "${2:-}")"
  [ -f "$__self__lock__seed__file" ] || return 0
  __self__lock__seed__prefix="  \"seed_$1\": "
  while IFS= read -r __self__lock__seed__line; do
    case "$__self__lock__seed__line" in
      "$__self__lock__seed__prefix"*)
        __self__lock__seed__value="${__self__lock__seed__line#"$__self__lock__seed__prefix"}"
        println "${__self__lock__seed__value%,}"
        return 0
        ;;
    esac
  done < "$__self__lock__seed__file"
}

: <<'PUB_FUN'
Sets the two seeds the lock of the repository <root> carries and writes it,
keeping everything else the lock holds.

args:
  $1  The doc seed
  $2  The line seed
  $3  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__set_seeds() {
  __self__lock__set_seeds__lock="$(self__lock__read "${3:-}")"
  __self__lock__set_seeds__lock="$(@set "$__self__lock__set_seeds__lock" '.seed_doc' "$1")"
  __self__lock__set_seeds__lock="$(@set "$__self__lock__set_seeds__lock" '.seed_line' "$2")"
  self__lock__write "$__self__lock__set_seeds__lock" "${3:-}"
}

: <<'PUB_FUN'
Sets the tools the resolver derived, the map dependencies.tools of the
lock of the repository <root>, and writes it, keeping everything else the
lock holds.

args:
  $1  The tools by channel, as a struct: {<channel>: {<tool>: {version, ...}}}
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__set_tools() {
  __self__lock__set_tools__lock="$(self__lock__read "${2:-}")"
  __self__lock__set_tools__lock="$(@set "$__self__lock__set_tools__lock" '.dependencies.tools' "$1")"
  self__lock__write "$__self__lock__set_tools__lock" "${2:-}"
}

: <<'PUB_FUN'
Prints the tools by channel that a resolver's registry names, the map the
lock keeps under dependencies.tools. Each entry loses the channel it was
filed under, which becomes its key, and the directory it was read from,
which is a fact about one checkout and not about the tool.

args:
  $1  The resolver's registry: {<tool>: {channel, version, origin_dir, ...}}
PUB_FUN
self__lock__tools_of_registry() {
  @jq "$SHELLOPS_DIR/lib/self/lock_tools.jq" "$1"
}

: <<'FUN'
Prints the lock <lock> with its keys in the fixed order: seed_doc and
seed_line when the lock has them, then dependencies, then features.

args:
  $1  The lock, as a struct
FUN
__self__lock__canonical() {
  __self__lock__canonical__lock="$(@obj)"
  __self__lock__canonical__doc="$(@get "$1" '.seed_doc' '')"
  __self__lock__canonical__line="$(@get "$1" '.seed_line' '')"
  if @defined "$__self__lock__canonical__doc"; then
    __self__lock__canonical__lock="$(@set "$__self__lock__canonical__lock" '.seed_doc' "$__self__lock__canonical__doc")"
  fi
  if @defined "$__self__lock__canonical__line"; then
    __self__lock__canonical__lock="$(@set "$__self__lock__canonical__lock" '.seed_line' "$__self__lock__canonical__line")"
  fi
  __self__lock__canonical__lock="$(@set "$__self__lock__canonical__lock" '.dependencies' "$(@get "$1" '.dependencies' "$(@obj)")")"
  @set "$__self__lock__canonical__lock" '.features' "$(@get "$1" '.features' "$(@obj)")"
}
