#!/bin/sh

: <<'MODULE'
Git trees fetched at a commit into a cache directory, as plain files, and
never tracked (ADR 000048, ADR 000050). Each tree is one entry under
<cache>/<name>/<commit>/, holding that commit's files and no repository.
Beside the entry, <commit>.gitlinks lists the submodules the commit pins,
one "<path> <commit>" per line, so a caller can walk a dependency that
pins its own dependencies that way. A tree a dependency pins as a
submodule is mounted inside the dependency's tree by a link, so a
dependency that reads it by a path of its own finds it there.

The module is plain shell and calls no structs verb: a boot fetches the
trees before the structs library loads. It takes the cache directory from
its caller, so it knows nothing of where a repository keeps its cache.

  git__trees__ensure /p/.ops/cache strata https://forge/ksoft/strata.git 73e6...
    ->  /p/.ops/cache/strata/73e6.../shell/silt/api.sh exists
  git__trees__url ../strata.git https://forge/ksoft/shellops.git
    ->  https://forge/ksoft/strata.git
  git__trees__variable shell-logs
    ->  SHELL_LOGS_DIR
MODULE

: <<'PUB_FUN'
Sets __git__trees__entry__dir to where the cache <cache> keeps the tree
of the commit <commit> of the dependency <name>. Sets a variable rather
than printing, so asking forks nothing.

Usage: git__trees__entry <cache> <name> <commit>
PUB_FUN
git__trees__entry() {
  __git__trees__entry__dir="$1/$2/$3"
}

: <<'PUB_FUN'
Prints where the cache <cache> keeps the tree of the commit <commit> of
the dependency <name>, whether or not the tree is present.

  git__trees__dir /p/.ops/cache strata 73e6...   ->  /p/.ops/cache/strata/73e6...

Usage: git__trees__dir <cache> <name> <commit>
PUB_FUN
git__trees__dir() {
  git__trees__entry "$1" "$2" "$3"
  println "$__git__trees__entry__dir"
}

: <<'PUB_FUN'
Makes the tree of the commit <commit> of the dependency <name>, fetched
from <url>, present under the cache <cache>, and sets
__git__trees__entry__dir to it. Fetches the tree when it is absent, and
leaves the trees of other commits of <name> as they are: a lock may name
one dependency at two commits, and git__trees__prune removes the trees a
caller no longer names. Fails, naming the commit and the repository, when
the tree is absent and cannot be fetched.

Usage: git__trees__ensure <cache> <name> <url> <commit>
PUB_FUN
git__trees__ensure() {
  git__trees__entry "$1" "$2" "$4"
  if [ -d "$__git__trees__entry__dir" ]; then
    return 0
  fi
  __git__trees__install "$1" "$2" "$3" "$4"
}

: <<'PUB_FUN'
Prints the submodules the commit <commit> of the dependency <name> pins,
one "<path> <commit>" per line, and nothing when it pins none or the tree
is absent from the cache <cache>.

  git__trees__gitlinks /p/.ops/cache strata 73e6...
    ->  shell/.logs 7f3dd9d59cd09d237c70e50bb68e795ebf56dc57
        shell/.ops 57bcedf07ccd40fcf477e9bbba59acb26a2c97d9

Usage: git__trees__gitlinks <cache> <name> <commit>
PUB_FUN
git__trees__gitlinks() {
  git__trees__entry "$1" "$2" "$3"
  if [ -f "$__git__trees__entry__dir.gitlinks" ]; then
    cat "$__git__trees__entry__dir.gitlinks"
  fi
}

: <<'PUB_FUN'
Links the tree of the commit <commit> of <name> into the tree of the
commit <parent_commit> of <parent> at the path <path>, both under the
cache <cache>, replacing whatever stands at that path. The link is
relative, so the cache can move whole.

  git__trees__mount /p/.ops/cache strata 73e6... shell/.logs shell-logs 7f3d...
    ->  /p/.ops/cache/strata/73e6.../shell/.logs -> ../../../shell-logs/7f3d...

Usage: git__trees__mount <cache> <parent> <parent_commit> <path> <name> <commit>
PUB_FUN
git__trees__mount() {
  git__trees__entry "$1" "$2" "$3"
  __git__trees__mount__at="$__git__trees__entry__dir/$4"
  __git__trees__mount__target="$(__git__trees__ups "$4")$5/$6"
  rm -rf "$__git__trees__mount__at"
  mkdir -p "$(dirname "$__git__trees__mount__at")"
  ln -s "$__git__trees__mount__target" "$__git__trees__mount__at"
}

: <<'PUB_FUN'
Prints the repository <declared> names, resolved against <base>: a URL
or an absolute path as it is, and a relative one as git resolves a
.gitmodules URL, each "../" climbing one segment from <base> itself.

  git__trees__url ../strata.git https://forge/ksoft/shellops.git
    ->  https://forge/ksoft/strata.git
  git__trees__url ../libraries/shell-goldens.git https://forge/ksoft/strata.git
    ->  https://forge/ksoft/libraries/shell-goldens.git
  git__trees__url /forge/strata.git https://forge/ksoft/shellops.git
    ->  /forge/strata.git

Usage: git__trees__url <declared> <base>
PUB_FUN
git__trees__url() {
  if [ "$(git__trees__url_is_absolute "$1")" = true ]; then  # structs-lint: allow -- plain shell, loaded before structs
    println "$1"
    return 0
  fi
  __git__trees__url__base="$2"
  __git__trees__url__rest="$1"
  while [ "${__git__trees__url__rest#../}" != "$__git__trees__url__rest" ]; do
    __git__trees__url__base="${__git__trees__url__base%/*}"
    __git__trees__url__rest="${__git__trees__url__rest#../}"
  done
  printf '%s/%s\n' "$__git__trees__url__base" "$__git__trees__url__rest"
}

: <<'PUB_FUN'
Prints the URL of the repository named <name> beside the repository at
<base>: the same host and owner, with the same .git ending, and -staging
on the name when the repository at <base> carries it, since a host
without groups marks its staging copies that way.

  git__trees__sibling https://forge/ksoft/strata.git shell-logs             ->  https://forge/ksoft/shell-logs.git
  git__trees__sibling https://github.com/org/shellops-staging.git strata   ->  https://github.com/org/strata-staging.git
  git__trees__sibling git@forge:ksoft/strata shell-logs                    ->  git@forge:ksoft/shell-logs

Usage: git__trees__sibling <base> <name>
PUB_FUN
git__trees__sibling() {
  __git__trees__sibling__owner="${1%/*}"
  __git__trees__sibling__self="${1##*/}"
  __git__trees__sibling__ending=""
  case "$__git__trees__sibling__self" in
    *.git)
      __git__trees__sibling__ending=".git"
      __git__trees__sibling__self="${__git__trees__sibling__self%.git}"
      ;;
  esac
  case "$__git__trees__sibling__self" in
    *-staging) printf '%s/%s-staging%s\n' "$__git__trees__sibling__owner" "$2" "$__git__trees__sibling__ending" ;;
    *)         printf '%s/%s%s\n' "$__git__trees__sibling__owner" "$2" "$__git__trees__sibling__ending" ;;
  esac
}

: <<'PUB_FUN'
Prints true when <url> names a repository on its own: a URL with a
scheme, an absolute path, or git's scp-like "user@host:path" form. Prints
false for a path such as "../strata.git", which git resolves against the
repository that declared it.

  git__trees__url_is_absolute https://forge/ksoft/strata.git  ->  true
  git__trees__url_is_absolute ../strata.git                   ->  false

Usage: git__trees__url_is_absolute <url>
PUB_FUN
git__trees__url_is_absolute() {
  case "$1" in
    *://* | /* | *@*:*)
      println true
      ;;
    *)
      println false
      ;;
  esac
}

: <<'PUB_FUN'
Prints the name of the variable that names a dependency's tree: the
dependency's name in upper case, with each dash a low line, and _DIR
after it.

  git__trees__variable shell-logs   ->  SHELL_LOGS_DIR

Usage: git__trees__variable <name>
PUB_FUN
git__trees__variable() {
  printf '%s_DIR\n' "$1" | tr 'a-z-' 'A-Z_'
}

: <<'PUB_FUN'
Prints the URL of the repository <root>'s origin remote. Fails, saying so,
when the repository has none.

Usage: git__trees__origin <root>
PUB_FUN
git__trees__origin() {
  if ! __git__trees__git -C "$1" remote get-url origin 2>/dev/null; then
    error "$1 has no origin to find its dependencies beside"
    return 1
  fi
}

: <<'FUN'
Fetches the tree of the commit <commit> of <name> from <url> into the
cache <cache>, and writes the submodules it pins beside it. Fails, saying
why, when the fetch fails.

Usage: __git__trees__install <cache> <name> <url> <commit>
FUN
__git__trees__install() {
  __git__trees__install__fresh="$__git__trees__entry__dir.$$"

  if ! __git__trees__fetch_commit "$3" "$4" "$__git__trees__install__fresh"; then
    rm -rf "$__git__trees__install__fresh"
    error "$2 at $4 could not be fetched from $3"
    return 1
  fi

  __git__trees__git -C "$__git__trees__install__fresh" ls-tree -r HEAD \
    | awk '$2 == "commit" { print $4, $3 }' \
    > "$__git__trees__install__fresh.gitlinks"
  rm -rf "${__git__trees__install__fresh:?}/.git"
  __git__trees__publish "$__git__trees__install__fresh"
}

: <<'FUN'
Runs git with <args> on the repository the arguments name, whatever
repository the caller is in. A git hook exports GIT_DIR and the variables
beside it, and git obeys them over -C, so a shell loaded inside a hook would
otherwise act on the hook's repository.

Usage: __git__trees__git <args...>
FUN
__git__trees__git() {
  (
    # shellcheck disable=SC2046  # one variable name per word, on purpose
    unset $(git rev-parse --local-env-vars)
    git "$@"
  )
}

: <<'FUN'
Checks the commit <commit> of the repository <url> out at <dir>, fetching
that commit alone.

Usage: __git__trees__fetch_commit <url> <commit> <dir>
FUN
__git__trees__fetch_commit() {
  __git__trees__fetch_commit__url="$(git__trees__fetch_url "$1")"
  mkdir -p "$3" || return 1
  __git__trees__git -C "$3" init -q || return 1
  __git__trees__git -C "$3" fetch -q --depth 1 "$__git__trees__fetch_commit__url" "$2" 2>/dev/null || return 1
  __git__trees__git -C "$3" -c advice.detachedHead=false checkout -q FETCH_HEAD
}

: <<'PUB_FUN'
Prints the URL git fetches <url> from. In a CI job, a URL on the CI
server carries the job token, which is how a job reads a private
repository the project is allowed to; every other URL is printed as it
is. The declared URL, not this one, is what a message names.

  CI_SERVER_URL=https://forge CI_JOB_TOKEN=t \
    git__trees__fetch_url https://forge/ksoft/strata.git
    ->  https://gitlab-ci-token:t@forge/ksoft/strata.git

Usage: git__trees__fetch_url <url>
PUB_FUN
git__trees__fetch_url() {
  if [ -z "${CI_JOB_TOKEN:-}" ] || [ -z "${CI_SERVER_URL:-}" ]; then
    println "$1"
    return 0
  fi
  case "$1" in
    "$CI_SERVER_URL"/*)
      printf '%s://gitlab-ci-token:%s@%s%s\n' \
        "${CI_SERVER_URL%%://*}" \
        "$CI_JOB_TOKEN" \
        "${CI_SERVER_URL#*://}" \
        "${1#"$CI_SERVER_URL"}"
      ;;
    *)
      println "$1"
      ;;
  esac
}

: <<'FUN'
Puts the fresh tree <fresh> and its gitlinks in place as the entry
git__trees__entry named. When an entry stands there already, another
shell fetched it first, and <fresh> is dropped.

Usage: __git__trees__publish <fresh>
FUN
__git__trees__publish() {
  if [ -d "$__git__trees__entry__dir" ]; then
    rm -rf "$1" "$1.gitlinks"
    return 0
  fi
  mv "$1.gitlinks" "$__git__trees__entry__dir.gitlinks"
  mv "$1" "$__git__trees__entry__dir"
}

: <<'PUB_FUN'
Removes every tree of the dependency <name> under the cache <cache>, and
its gitlinks, but the ones at the commits <commit...>, so the cache keeps
the trees a lock names and no more. A tree another shell is still
fetching, named with its pid, and its gitlinks are left to it.

  git__trees__prune /p/.ops/cache shell-goldens 0bed... 5cbd...
    ->  /p/.ops/cache/shell-goldens holds 0bed..., 5cbd... and their gitlinks

Usage: git__trees__prune <cache> <name> <commit...>
PUB_FUN
git__trees__prune() {
  __git__trees__prune__dir="$1/$2"
  shift 2
  for __git__trees__prune__entry in "$__git__trees__prune__dir"/*; do
    [ -e "$__git__trees__prune__entry" ] || continue
    __git__trees__prune__commit="$(__git__trees__commit_of_entry "${__git__trees__prune__entry##*/}")"
    if [ -z "$__git__trees__prune__commit" ]; then  # structs-lint: allow -- plain shell, loaded before structs
      continue
    fi
    if [ "$(__git__trees__kept "$__git__trees__prune__commit" "$@")" = true ]; then  # structs-lint: allow -- plain shell, loaded before structs
      continue
    fi
    rm -rf "$__git__trees__prune__entry"
  done
}

: <<'FUN'
Prints the commit the cache entry <entry> belongs to: the entry's own
name for a tree, and the name before .gitlinks for a gitlinks file.
Prints nothing for a tree another shell is still fetching, named with its
pid, or for that tree's gitlinks.

  __git__trees__commit_of_entry 5cbd...           ->  5cbd...
  __git__trees__commit_of_entry 5cbd....gitlinks  ->  5cbd...
  __git__trees__commit_of_entry 5cbd....4242      ->  (nothing)

Usage: __git__trees__commit_of_entry <entry>
FUN
__git__trees__commit_of_entry() {
  case "$1" in
    *.*.gitlinks) ;;
    *.gitlinks) println "${1%.gitlinks}" ;;
    *.*) ;;
    *) println "$1" ;;
  esac
}

: <<'FUN'
Prints true when the commit <commit> is among <commit...>, false
otherwise.

Usage: __git__trees__kept <commit> <commit...>
FUN
__git__trees__kept() {
  __git__trees__kept__commit="$1"
  shift
  for __git__trees__kept__each in "$@"; do
    if [ "$__git__trees__kept__each" = "$__git__trees__kept__commit" ]; then
      println true
      return 0
    fi
  done
  println false
}

: <<'FUN'
Prints the "../" that climbs from the directory the path <path> names,
inside a tree's entry, up to the cache: one for each segment of the path,
and one more for the entry's own directory.

  __git__trees__ups shell/.logs   ->  ../../../

Usage: __git__trees__ups <path>
FUN
__git__trees__ups() {
  __git__trees__ups__rest="$1"
  __git__trees__ups__out="../../"
  while [ "${__git__trees__ups__rest#*/}" != "$__git__trees__ups__rest" ]; do
    __git__trees__ups__out="$__git__trees__ups__out../"
    __git__trees__ups__rest="${__git__trees__ups__rest#*/}"
  done
  println "$__git__trees__ups__out"
}
