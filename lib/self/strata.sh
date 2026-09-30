#!/bin/sh

: <<'MODULE'
The strata tree shellops runs on, fetched and never tracked (ADR 000048).
strata is the repository that holds SILT, the library the structs verbs run
on. shellops names one strata commit, in .envrc, and this module makes that
commit's files present under shellops' cache and points SILT_DIR at them.

.envrc asks this module on every shell. When the tree is already there the
answer costs one file test. When it is not, the module fetches the commit
from the forge, and the shell-logs commit strata pins beside it, because
SILT reports its refusals through shell-logs.

The module is plain shell and calls no structs verb: structs loads after
it, and will not load without the tree.

  self__strata__ensure 73e61986a6b809a25798dadd9d90d620b6d25490
    ->  SILT_DIR=$SHELLOPS_DIR/.ops/cache/strata/73e61986.../shell/silt
MODULE

# CONST: Where shellops' cache holds the strata trees, one per commit, under the cache of ADR 000011.
__self__strata__CACHE='.ops/cache/strata'

# CONST: The path inside a strata tree where it keeps shell-logs.
__self__strata__LOGS='shell/.logs'

: <<'PUB_FUN'
Sets __self__strata__entry__dir to where shellops keeps the strata tree of
the commit <commit>. Sets a variable rather than printing, so asking forks
nothing.

Usage: self__strata__entry <commit>
PUB_FUN
self__strata__entry() {
  __self__strata__entry__dir="$SHELLOPS_DIR/$__self__strata__CACHE/$1"
}

: <<'PUB_FUN'
Makes the strata tree of the commit <commit> present and exports SILT_DIR,
the directory of its SILT library. Fetches the tree when it is absent and
removes the trees of other commits. Fails, naming the commit and where it
looked, when the tree is absent and cannot be fetched.

STRATA_URL names the repository to fetch from. Without it, the repository
is "strata.git" beside the one shellops' own origin names.

Usage: self__strata__ensure <commit>
PUB_FUN
self__strata__ensure() {
  self__strata__entry "$1"
  if [ ! -f "$__self__strata__entry__dir/shell/silt/api.sh" ]; then
    __self__strata__install "$1" || return 1
  fi

  SILT_DIR="$__self__strata__entry__dir/shell/silt"
  export SILT_DIR
}

: <<'FUN'
Fetches the strata tree of the commit <commit> into the cache and removes
the trees of other commits. Fails, saying why, when the repository cannot
be named or the fetch fails.

Usage: __self__strata__install <commit>
FUN
__self__strata__install() {
  __self__strata__url || return 1
  __self__strata__install__fresh="$__self__strata__entry__dir.$$"

  if ! __self__strata__fetch_tree "$__self__strata__url__url" "$1" "$__self__strata__install__fresh"; then
    rm -rf "$__self__strata__install__fresh"
    error "strata at $1 could not be fetched from $__self__strata__url__url; structs runs on it, so no shell loads without it"
    return 1
  fi

  __self__strata__publish "$__self__strata__install__fresh"
  __self__strata__prune
}

: <<'FUN'
Sets __self__strata__url__url to the repository strata is fetched from:
STRATA_URL when it is set, and otherwise "strata.git" beside the repository
shellops' origin names. Fails, saying so, when shellops has no origin to
read.

Usage: __self__strata__url
FUN
__self__strata__url() {
  __self__strata__url__url="${STRATA_URL:-}"
  [ -z "$__self__strata__url__url" ] || return 0  # structs-lint: allow -- plain shell, loaded before structs

  if ! __self__strata__url__origin="$(__self__strata__git -C "$SHELLOPS_DIR" remote get-url origin 2>/dev/null)"; then
    error "shellops at $SHELLOPS_DIR has no origin to find strata beside; set STRATA_URL to the repository"
    return 1
  fi
  __self__strata__url__url="${__self__strata__url__origin%/*}/strata.git"
}

: <<'FUN'
Runs git with <args> on the repository the arguments name, whatever
repository the caller is in. A git hook exports GIT_DIR and the variables
beside it, and git obeys them over -C, so a shell loaded inside a hook would
otherwise act on the hook's repository.

Usage: __self__strata__git <args...>
FUN
__self__strata__git() {
  (
    # shellcheck disable=SC2046  # one variable name per word, on purpose
    unset $(git rev-parse --local-env-vars)
    git "$@"
  )
}

: <<'FUN'
Writes the files of the commit <commit> of the repository <url> to <dir>,
with the shell-logs commit it pins under shell/.logs. shell-logs is fetched
from "shell-logs.git" beside <url>. The result is plain files: no
repository is left in <dir>. Fails when either fetch fails.

Usage: __self__strata__fetch_tree <url> <commit> <dir>
FUN
__self__strata__fetch_tree() {
  __self__strata__fetch_commit "$1" "$2" "$3" || return 1
  __self__strata__pinned_logs "$3" || return 1

  rm -rf "${3:?}/$__self__strata__LOGS" "${3:?}/.git"
  __self__strata__fetch_commit "${1%/*}/shell-logs.git" "$__self__strata__pinned_logs__commit" "$3/$__self__strata__LOGS" || return 1
  rm -rf "${3:?}/$__self__strata__LOGS/.git"
}

: <<'FUN'
Checks the commit <commit> of the repository <url> out at <dir>, fetching
that commit alone.

Usage: __self__strata__fetch_commit <url> <commit> <dir>
FUN
__self__strata__fetch_commit() {
  mkdir -p "$3" || return 1
  __self__strata__git -C "$3" init -q || return 1
  __self__strata__git -C "$3" fetch -q --depth 1 "$1" "$2" 2>/dev/null || return 1
  __self__strata__git -C "$3" -c advice.detachedHead=false checkout -q FETCH_HEAD
}

: <<'FUN'
Sets __self__strata__pinned_logs__commit to the shell-logs commit the
strata checkout at <dir> pins. Fails when the checkout pins none.

  160000 commit 7f3dd9d59cd0...	shell/.logs  ->  7f3dd9d59cd0...

Usage: __self__strata__pinned_logs <dir>
FUN
__self__strata__pinned_logs() {
  __self__strata__pinned_logs__entry="$(__self__strata__git -C "$1" ls-tree HEAD "$__self__strata__LOGS")" || return 1
  __self__strata__pinned_logs__commit="${__self__strata__pinned_logs__entry#* commit }"
  __self__strata__pinned_logs__commit="${__self__strata__pinned_logs__commit%%[!0-9a-f]*}"
  [ -n "$__self__strata__pinned_logs__commit" ]  # structs-lint: allow -- plain shell, loaded before structs
}

: <<'FUN'
Puts the fresh tree <fresh> in place as the entry self__strata__entry
named. When an entry stands there already, another shell fetched it first,
and <fresh> is dropped.

Usage: __self__strata__publish <fresh>
FUN
__self__strata__publish() {
  if [ -d "$__self__strata__entry__dir" ]; then
    rm -rf "$1"
    return 0
  fi
  mv "$1" "$__self__strata__entry__dir"
}

: <<'FUN'
Removes every strata tree in the cache but the entry self__strata__entry
named. A tree another shell is still fetching, named with its pid, is left
to it.

Usage: __self__strata__prune
FUN
__self__strata__prune() {
  for __self__strata__prune__entry in "$SHELLOPS_DIR/$__self__strata__CACHE"/*; do
    [ -e "$__self__strata__prune__entry" ] || continue
    case "${__self__strata__prune__entry##*/}" in
      *.*) continue ;;
    esac
    [ "$__self__strata__prune__entry" = "$__self__strata__entry__dir" ] && continue
    rm -rf "$__self__strata__prune__entry"
  done
}
