#!/bin/sh

: <<'MODULE'
The pins, .ops/cache/pins.sh: where each git dependency's tree is, derived
from the lock and sourced by .envrc, one exported variable per repository
(ADR 000049, ADR 000050). The boot reads the lock's git entries by walking
the lock's nesting in awk, makes each tree present, mounts the ones a
dependency pins as submodules, and writes the pins file, so a first boot
fetches every tree before the structs library loads and a later shell pays
one file test per tree.

A consumer runs on the run-time trees shellops' own lock names, strata
and shell-logs, from shellops' cache, whether or not its own lock names a
git dependency (ADR 000048): a consumer declares no strata. When its lock
names any, the consumer's trees are made present from its own cache after
shellops', and a name both locks carry is the consumer's.

A dependency's repository is resolved as .gitmodules resolves one:
relative to the repository that named it, which is this repository's
origin for a direct entry and the parent's repository for one reached
through it. <NAME>_URL in the environment names the repository instead.

  self__pins__ensure
    ->  .ops/cache/pins.sh:
          export STRATA_DIR="/p/.ops/cache/strata/73e6..."
          export SHELL_LOGS_DIR="/p/.ops/cache/shell-logs/7f3d..."
MODULE

# CONST: The cache, relative to the repository whose lock the pins are derived from, where the trees go (ADR 000011).
__self__pins__CACHE='.ops/cache'

# CONST: The pins file, relative to the repository whose lock it is derived from.
__self__pins__FILE='.ops/cache/pins.sh'

# CONST: The lock, relative to a repository's root.
__self__pins__LOCK='.ops/lock'

# CONST: The awk that reads the lock's lines by nesting, loaded before every program over the lock.
__self__pins__LINES_AWK="$SHELLOPS_DIR/lib/self/lock_lines.awk"

# CONST: The awk that prints the lock's git entries.
__self__pins__AWK="$SHELLOPS_DIR/lib/self/pins.awk"

# CONST: The repositories resolved so far in one run, as "<name>=<url>" words, so a child finds its parent's.
__self__pins__URLS=""

# CONST: The commits pinned so far in one run, as "<name>=<commit>" words, so a child finds its parent's tree.
__self__pins__COMMITS=""

: <<'PUB_FUN'
Prints the cache the repository <root> keeps its git trees in.

  self__pins__cache /p   ->  /p/.ops/cache

args:
  $1  The repository's root
PUB_FUN
self__pins__cache() {
  println "$1/$__self__pins__CACHE"
}

: <<'PUB_FUN'
Sets __self__pins__root__dir to the repository whose lock names the git
dependencies this shell runs on: PROJ when its lock names any, and
shellops' own checkout otherwise. Sets a variable rather than printing,
so asking forks nothing.

Usage: self__pins__root
PUB_FUN
self__pins__root() {
  __self__pins__root__dir="$SHELLOPS_DIR"
  if [ -f "${PROJ:-}/$__self__pins__LOCK" ] && [ -n "$(self__pins__entries "$PROJ/$__self__pins__LOCK")" ]; then  # structs-lint: allow -- plain shell, loaded before structs
    __self__pins__root__dir="$PROJ"
  fi
}

: <<'PUB_FUN'
Prints the git entries of the lock <lock>, one per line, as
"<name>|<commit>|<scope>|<repository>|<via>|<mount>", and nothing when
the lock names none or does not exist.

Usage: self__pins__entries <lock>
PUB_FUN
self__pins__entries() {
  [ -f "$1" ] || return 0
  awk -f "$__self__pins__LINES_AWK" -f "$__self__pins__AWK" "$1"
}

: <<'PUB_FUN'
Makes every git dependency present and exports a variable naming each
one's tree: the ones shellops' own lock names first, from shellops' cache,
and then the ones PROJ's lock names, from PROJ's cache, when it names any.
Each lock's pins file is written and sourced in that order, so a name both
locks carry is PROJ's. Does nothing when neither PROJ nor shellops has a
lock. Fails, saying which, when a tree cannot be fetched.

Usage: self__pins__ensure
PUB_FUN
self__pins__ensure() {
  self__pins__root
  if [ "$__self__pins__root__dir" != "$SHELLOPS_DIR" ]; then
    __self__pins__ensure_lock "$SHELLOPS_DIR" || return 1
  fi
  __self__pins__ensure_lock "$__self__pins__root__dir"
}

: <<'FUN'
Makes every git dependency the lock of the repository <root> names present
under its cache, writes its pins file when it is stale, and sources it.
Does nothing when the repository has no lock. Fails, saying which, when a
tree cannot be fetched.

Usage: __self__pins__ensure_lock <root>
FUN
__self__pins__ensure_lock() {
  __self__pins__ensure_lock__lock="$1/$__self__pins__LOCK"
  [ -f "$__self__pins__ensure_lock__lock" ] || return 0
  __self__pins__ensure_lock__file="$1/$__self__pins__FILE"

  if __self__pins__stale "$__self__pins__ensure_lock__lock" "$__self__pins__ensure_lock__file"; then
    __self__pins__write "$1" "$__self__pins__ensure_lock__lock" "$__self__pins__ensure_lock__file" || return 1
  fi
  . "$__self__pins__ensure_lock__file"
}

: <<'FUN'
Succeeds when the pins file <file> has to be written again: it is absent,
the lock <lock> changed after it was written, or a tree it names is gone.

Usage: __self__pins__stale <lock> <file>
FUN
__self__pins__stale() {
  [ -f "$2" ] || return 0
  [ -z "$(find "$1" -newer "$2")" ] || return 0  # structs-lint: allow -- plain shell, loaded before structs
  ! __self__pins__trees_present "$2"
}

: <<'FUN'
Succeeds when every tree the pins file <file> names is present, and fails
when one is missing, so a cache that lost a tree is fetched again.

Usage: __self__pins__trees_present <file>
FUN
__self__pins__trees_present() {
  __self__pins__trees_present__dirs="$(sed -n 's/^export [A-Z_]*_DIR="\(.*\)"$/\1/p' "$1")"
  args__call_with_lines __self__pins__dirs_present "$__self__pins__trees_present__dirs"
}

: <<'FUN'
Succeeds when every directory <dir...> exists, and fails at the first one
that does not.

args:
  $@  The directories
FUN
__self__pins__dirs_present() {
  for __self__pins__dirs_present__dir in "$@"; do
    [ -d "$__self__pins__dirs_present__dir" ] || return 1
  done
}

: <<'FUN'
Fetches every tree the lock <lock> names into the cache of <root>, mounts
the ones a dependency pins, and writes the pins file <file> whole, beside
the standing one and moved into place.

Usage: __self__pins__write <root> <lock> <file>
FUN
__self__pins__write() {
  __self__pins__write__root="$1"
  __self__pins__write__lock="$2"
  __self__pins__write__file="$3"
  __self__pins__write__fresh="$__self__pins__write__file.$$"
  self__pins__forget
  mkdir -p "$(dirname "$__self__pins__write__file")"
  printf '# Generated by shellops from %s: where each git dependency'"'"'s tree is. Sourced by .envrc.\n' "$__self__pins__LOCK" > "$__self__pins__write__fresh"

  __self__pins__write__entries="$(self__pins__entries "$__self__pins__write__lock")"
  if ! args__call_with_lines \
    __self__pins__pin_each \
    "$__self__pins__write__entries" \
    "$__self__pins__write__root" \
    "$__self__pins__write__fresh"; then
    rm -f "$__self__pins__write__fresh"
    return 1
  fi
  mv "$__self__pins__write__fresh" "$__self__pins__write__file"
}

: <<'FUN'
Pins each entry <entry...> under the cache of <root> and appends the export
line it prints to <file>. Fails at the first entry whose tree cannot be
fetched.

args:
  $1  The repository's root
  $2  The file the export lines are appended to
  $@  The entries, after those two, as self__pins__entries prints them
FUN
__self__pins__pin_each() {
  __self__pins__pin_each__root="$1"
  __self__pins__pin_each__file="$2"
  shift 2
  for __self__pins__pin_each__entry in "$@"; do
    args__call_with_fields __self__pins__pin "$__self__pins__pin_each__entry" '|' "$__self__pins__pin_each__root" >> "$__self__pins__pin_each__file" || return 1
  done
}

: <<'FUN'
Makes the tree of the dependency <name> at <commit> present under the
cache of <root>, mounts it at <mount> inside the tree of <via> when the
entry has a parent, and prints the export line that names it. Fails,
saying which, when the tree cannot be fetched. The fields are one lock
entry as self__pins__entries prints it, and the ones it lacks are empty.

args:
  $1  The repository's root
  $2  The dependency's name
  $3  The commit it is pinned at
  $4  The scope, run-time or dev-time
  $5  The repository it is fetched from, when declared
  $6  The parent it is reached through, when it has one
  $7  The path it is mounted at inside the parent, when it has one
FUN
__self__pins__pin() {
  __self__pins__pin__root="$1"
  __self__pins__pin__name="${2:-}"
  __self__pins__pin__commit="${3:-}"
  __self__pins__pin__repository="${5:-}"
  __self__pins__pin__via="${6:-}"
  __self__pins__pin__mount="${7:-}"

  __self__pins__pin__url="$(self__pins__url "$__self__pins__pin__root" "$__self__pins__pin__name" "$__self__pins__pin__repository" "$__self__pins__pin__via")" || return 1
  git__trees__ensure "$(self__pins__cache "$__self__pins__pin__root")" "$__self__pins__pin__name" "$__self__pins__pin__url" "$__self__pins__pin__commit" || return 1
  __self__pins__pin__dir="$(git__trees__dir "$(self__pins__cache "$__self__pins__pin__root")" "$__self__pins__pin__name" "$__self__pins__pin__commit")"
  self__pins__remember "$__self__pins__pin__name" "$__self__pins__pin__url" "$__self__pins__pin__commit"

  if [ -n "$__self__pins__pin__via" ] && [ -n "$__self__pins__pin__mount" ]; then
    __self__pins__pin__parent_commit="$(__self__pins__commit_of "$__self__pins__pin__via")"
    git__trees__mount "$(self__pins__cache "$__self__pins__pin__root")" "$__self__pins__pin__via" "$__self__pins__pin__parent_commit" "$__self__pins__pin__mount" "$__self__pins__pin__name" "$__self__pins__pin__commit"
  fi

  printf 'export %s="%s"\n' "$(git__trees__variable "$__self__pins__pin__name")" "$__self__pins__pin__dir"
}

: <<'PUB_FUN'
Prints the repository the dependency <name> is fetched from: <NAME>_URL
from the environment when set, else <repository> as it is when it names a
repository on its own, else <repository> resolved against the repository
that named it, the parent <via>'s when there is one and the origin of
<root> otherwise. A dependency that declares no repository is
"../<name>.git" beside the one that named it. Only a relative repository
needs <root> to have an origin. The parent must have been remembered with
self__pins__remember.

  self__pins__url /p strata '' ''                             ->  https://forge/ksoft/strata.git
  self__pins__url /p shell-logs ../shell-logs.git strata      ->  https://forge/ksoft/shell-logs.git
  self__pins__url /p shell-docs https://forge/x/shell-docs.git ''  ->  https://forge/x/shell-docs.git

Usage: self__pins__url <root> <name> <repository> <via>
PUB_FUN
self__pins__url() {
  __self__pins__url__override="$(__self__pins__override "$2")"
  if [ -n "$__self__pins__url__override" ]; then  # structs-lint: allow -- plain shell, loaded before structs
    println "$__self__pins__url__override"
    return 0
  fi
  __self__pins__url__declared="${3:-../$2.git}"
  if [ "$(git__trees__url_is_absolute "$__self__pins__url__declared")" = true ]; then  # structs-lint: allow -- plain shell, loaded before structs
    println "$__self__pins__url__declared"
    return 0
  fi
  if [ -n "$4" ]; then
    __self__pins__url__base="$(__self__pins__url_of "$4")"
  else
    __self__pins__url__base="$(git__trees__origin "$1")" || return 1
  fi
  git__trees__url "$__self__pins__url__declared" "$__self__pins__url__base"
}

: <<'FUN'
Prints the value of <NAME>_URL in the environment for the dependency
<name>, or nothing when it is unset.

Usage: __self__pins__override <name>
FUN
__self__pins__override() {
  __self__pins__override__variable="$(git__trees__variable "$1")"
  __self__pins__override__variable="${__self__pins__override__variable%_DIR}_URL"
  eval "printf '%s\n' \"\${$__self__pins__override__variable:-}\""
}

: <<'PUB_FUN'
Records that the dependency <name> was fetched from <url> at <commit>,
so a dependency reached through it resolves its repository and mounts
against it.

Usage: self__pins__remember <name> <url> <commit>
PUB_FUN
self__pins__remember() {
  __self__pins__URLS="$__self__pins__URLS $1=$2"
  __self__pins__COMMITS="$__self__pins__COMMITS $1=$3"
}

: <<'PUB_FUN'
Forgets every dependency remembered in this run, before a new run.

Usage: self__pins__forget
PUB_FUN
self__pins__forget() {
  __self__pins__URLS=""
  __self__pins__COMMITS=""
}

: <<'FUN'
Prints the repository the dependency <name> was fetched from in this run,
and nothing when it has not been.

Usage: __self__pins__url_of <name>
FUN
__self__pins__url_of() {
  __self__pins__lookup "$__self__pins__URLS" "$1"
}

: <<'FUN'
Prints the commit the dependency <name> was pinned at in this run, and
nothing when it has not been.

Usage: __self__pins__commit_of <name>
FUN
__self__pins__commit_of() {
  __self__pins__lookup "$__self__pins__COMMITS" "$1"
}

: <<'FUN'
Prints the value of <name> in the "<name>=<value>" words of <table>, and
nothing when the table has no such word.

Usage: __self__pins__lookup <table> <name>
FUN
__self__pins__lookup() {
  for __self__pins__lookup__word in $1; do
    case "$__self__pins__lookup__word" in
      "$2="*) printf '%s\n' "${__self__pins__lookup__word#"$2="}" ;;
    esac
  done
}
