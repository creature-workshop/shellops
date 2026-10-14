#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/self/lock/reconcile.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
The lock, .ops/lock: what the resolver derives from the declarations under
.ops/config, and the one derived file a repository tracks (ADR 000049, and
ADR.21@global for what every repository carries). Nobody edits it by hand.
It has two keys that are never one map: dependencies, the resolved graph,
with the git repositories under dependencies.git and the tools by channel
under dependencies.tools, and features, the health report of the
repository's own features. Beside them sit, under seeds, the doc seed and the line seed the owner's Strata
ids are drawn from (ADR 000035), and under release the record the release
job writes: latest, the version the repository last recorded, and stable,
the last clean release (ADR 000044). After those four comes a section for
each resolver that derives one from a declaration under .ops/config, named
after that declaration: intake, for example, is what ops intake derived
from intake.yaml. This module owns the file's shape and no section's; the
resolver that writes a section owns what it holds.

Its shape is fixed so that a boot reads what it needs with no JSON reader:
pretty JSON, one member per line, the four named maps at the root in this
order, seeds, release, dependencies, features, the first two only when the
lock has them, then the resolvers' sections in alphabetical order.
self__lock__seed reads a seed by
walking that nesting in awk, before the structs library has loaded.

  {
    "seeds": { "doc": 335499942, "line": 2931084477 },
    "release": { "latest": "0.66.0-dev.122", "stable": "0.65.0" },
    "dependencies": { "tools": { "system": { "jq": { "version": "1.6" } } } },
    "features": {}
  }

  self__lock__seed doc /p        ->  335499942
  self__lock__record latest /p   ->  0.66.0-dev.122
MODULE

# CONST: The lock's path under a repository.
__self__lock__FILE='.ops/lock'

# CONST: The key the seeds sit under.
__self__lock__SEEDS='seeds'

# CONST: The key the release record sits under.
__self__lock__RELEASE='release'

# CONST: The awk that reads the lock's lines by nesting, which every program over the lock loads first.
__self__lock__LINES_AWK="$SHELLOPS_DIR/lib/self/lock/lines.awk"

# CONST: The awk that prints the scalar at a dotted path of the lock.
__self__lock__PATH_AWK="$SHELLOPS_DIR/lib/self/lock/path.awk"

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
seeds first when the lock has them, then the release record when it has
one, then dependencies, then features, then the resolvers' sections in
alphabetical order, pretty-printed. Writes a fresh file and moves it into place, so no reader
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
<root> carries under seeds, or nothing when the repository has no lock or
the lock carries no such seed. Reads the lock by its nesting in awk and
no JSON reader, so a caller that runs before the structs library loads
can ask.

  self__lock__seed doc /p   ->  335499942

args:
  $1  Which seed: doc or line
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__seed() {
  __self__lock__seed__file="$(self__lock__path "${2:-}")"
  [ -f "$__self__lock__seed__file" ] || return 0
  awk \
    -v WANT="$__self__lock__SEEDS.$1" \
    -f "$__self__lock__LINES_AWK" \
    -f "$__self__lock__PATH_AWK" \
    "$__self__lock__seed__file"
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
  __self__lock__set_seeds__lock="$(@set "$__self__lock__set_seeds__lock" ".$__self__lock__SEEDS.doc" "$1")"
  __self__lock__set_seeds__lock="$(@set "$__self__lock__set_seeds__lock" ".$__self__lock__SEEDS.line" "$2")"
  self__lock__write "$__self__lock__set_seeds__lock" "${3:-}"
}

: <<'PUB_FUN'
Prints the field <field> of the release record the lock of the repository
<root> carries under release, latest or stable, or nothing when
the repository has no lock or the lock carries no such field.

  self__lock__record latest /p   ->  0.66.0-dev.122

args:
  $1  The field: latest or stable
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__record() {
  @get "$(self__lock__read "${2:-}")" ".$__self__lock__RELEASE.$1" ''
}

: <<'PUB_FUN'
Sets the field <field> of the release record, latest or stable, to
<value> in the lock of the repository <root> and writes it, keeping
everything else the lock holds.

args:
  $1  The field: latest or stable
  $2  The value
  $3  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__set_record() {
  __self__lock__set_record__lock="$(self__lock__read "${3:-}")"
  __self__lock__set_record__lock="$(@set "$__self__lock__set_record__lock" ".$__self__lock__RELEASE.$1" "$2")"
  self__lock__write "$__self__lock__set_record__lock" "${3:-}"
}

: <<'PUB_FUN'
Prints the section <name> of the lock of the repository <root>: what the
resolver of the declaration <name> under .ops/config derived from it, as a
struct, or the empty map when the lock records none. ops intake, for
example, keeps under intake, for each custom address, the id of the email
intake in Linear and the address Linear generated for it.

  self__lock__section intake /p
    ->  {"docs@example.com":{"id":"3a1c...","address":"2371...@intake.linear.app"}}

args:
  $1  The section's name, which is the declaration's
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__section() {
  @get "$(self__lock__read "${2:-}")" ".$1" "$(@obj)"
}

: <<'PUB_FUN'
Sets the section <name> of the lock of the repository <root> to <value> and
writes it, keeping everything else the lock holds.

args:
  $1  The section's name, which is the declaration's
  $2  The section, as a struct
  $3  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__set_section() {
  __self__lock__set_section__lock="$(self__lock__read "${3:-}")"
  __self__lock__set_section__lock="$(@set "$__self__lock__set_section__lock" ".$1" "$2")"
  self__lock__write "$__self__lock__set_section__lock" "${3:-}"
}

: <<'PUB_FUN'
Prints the git dependencies the lock of the repository <root> records,
the map dependencies.git: every repository the resolver reached, at the
commit it chose, with its scope, the repository it was declared as when
one was, and the dependency it was reached through and the path it is
mounted at when it was pinned as a submodule (ADR 000050). The empty map
when the lock records none.

  self__lock__git /p
    ->  {"strata":{"commit":"73e6...","scope":"run-time"},
         "shell-logs":{"commit":"7f3d...","scope":"run-time","repository":"../shell-logs.git","via":"strata","mount":"shell/.logs"}}

args:
  $1  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__git() {
  @get "$(self__lock__read "${1:-}")" '.dependencies.git' "$(@obj)"
}

: <<'PUB_FUN'
Sets the git dependencies the resolver derived, the map dependencies.git
of the lock of the repository <root>, and writes it, keeping everything
else the lock holds.

args:
  $1  The git dependencies, as a struct: {<name>: {commit, scope, ...}}
  $2  The repository's root; $PROJ when omitted
PUB_FUN
self__lock__set_git() {
  __self__lock__set_git__lock="$(self__lock__read "${2:-}")"
  __self__lock__set_git__lock="$(@set "$__self__lock__set_git__lock" '.dependencies.git' "$1")"
  self__lock__write "$__self__lock__set_git__lock" "${2:-}"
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
  @jq "$SHELLOPS_DIR/lib/self/lock/tools.jq" "$1"
}

: <<'FUN'
Prints the lock <lock> with its keys in the fixed order: seeds and release
when the lock has them, then dependencies, then features, then the
resolvers' sections in alphabetical order.

args:
  $1  The lock, as a struct
FUN
__self__lock__canonical() {
  __self__lock__canonical__lock="$(@obj)"
  __self__lock__canonical__lock="$(__self__lock__carry "$__self__lock__canonical__lock" "$1" "$__self__lock__SEEDS")"
  __self__lock__canonical__lock="$(__self__lock__carry "$__self__lock__canonical__lock" "$1" "$__self__lock__RELEASE")"
  __self__lock__canonical__lock="$(@set "$__self__lock__canonical__lock" '.dependencies' "$(@get "$1" '.dependencies' "$(@obj)")")"
  __self__lock__canonical__lock="$(@set "$__self__lock__canonical__lock" '.features' "$(@get "$1" '.features' "$(@obj)")")"
  __self__lock__carry_sections "$__self__lock__canonical__lock" "$1"
}

: <<'FUN'
Prints <lock> with every top-level map of <source> that is not one of the
four named keys set on it, in alphabetical order, so that a resolver's
section is kept with nothing of this module knowing it.

args:
  $1  The lock being built, as a struct
  $2  The lock the sections are read from, as a struct
FUN
__self__lock__carry_sections() {
  @reduce __self__lock__carry_section "$(@keys "$2")" "$1" "$2"
}

: <<'FUN'
@reduce callback: sets the top-level map <key> of <source> on <lock> unless
the key is one of the four named ones, which the canonical order placed.

args:
  $1  The lock being built, as a struct
  $2  The key, wrapped
  $3  The lock the section is read from, as a struct
FUN
__self__lock__carry_section() {
  __self__lock__carry_section__key="$(@unwrap "$2")"
  if @is_true "$(__self__lock__named_key "$__self__lock__carry_section__key")"; then
    println "$1"
  else
    @set "$1" ".$__self__lock__carry_section__key" "$(@get "$3" ".$__self__lock__carry_section__key")"
  fi
}

: <<'FUN'
Prints true when <key> is one of the four named keys of the lock, seeds,
release, dependencies or features, and false otherwise.

args:
  $1  A top-level key
FUN
__self__lock__named_key() {
  case "$1" in
    seeds|release|dependencies|features) @true ;;
    *) @false ;;
  esac
}

: <<'FUN'
Prints <lock> with the top-level map <key> of <source> set on it when
<source> has one, and <lock> as it is when it does not.

args:
  $1  The lock being built, as a struct
  $2  The lock the map is read from, as a struct
  $3  The map's key
FUN
__self__lock__carry() {
  __self__lock__carry__value="$(@get "$2" ".$3" '')"
  if @defined "$__self__lock__carry__value"; then
    @set "$1" ".$3" "$__self__lock__carry__value"
  else
    println "$1"
  fi
}
