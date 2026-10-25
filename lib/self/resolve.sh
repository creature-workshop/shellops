#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/self/config.sh" \
  "$SHELLOPS_DIR/lib/self/dependencies/api.sh" \
  "$SHELLOPS_DIR/lib/self/lock/api.sh" \
  "$SHELLOPS_DIR/lib/git/trees/api.sh" \
  "$SHELLOPS_DIR/lib/self/pins.sh" \
  "$SHELLOPS_DIR/lib/args/lines.sh"

: <<'MODULE'
The resolver over a repository's git dependencies (ADR 000050): what ops
install derives the lock's dependencies.git from.

A run-time dependency is an entry of imports.yaml, a dev-time one an
entry of the git channel of tools.yaml. Each names the commit it is pinned
at, as commit in imports.yaml and as version in the git channel, where a
commit is what a tool's version is, and may name the repository it is
fetched from, as .gitmodules writes one, relative to the repository that
declares it. The resolver fetches each tree and walks the run-time ones: a
dependency with a lock contributes the run-time entries of its lock,
reached through it; one without a lock, since it has not converted,
contributes the submodules it pins, each recorded with the path it is
mounted at, except a vendored shellops, which is this resolver. A dev-time
dependency is fetched and not walked.

One commit of a repository per process: a repository reached at two
commits is refused, naming both paths, until repositories certify their
features and the newest certified commit can be chosen instead.

An entry on its way through the resolver is one struct:

  {name, commit, repository, scope, via, mount, path}

where path is the chain it was reached by, "strata > shell-logs", for a
refusal to name. The lock keeps the entry without its name and path.

  self__resolve__git /p
    ->  {"strata":{"commit":"73e6...","scope":"run-time"},
         "shell-logs":{"commit":"7f3d...","scope":"run-time","repository":"../shell-logs.git","via":"strata","mount":"shell/.logs"}}
MODULE

# CONST: The name a vendored copy of this resolver has in a dependency's .gitmodules, which is never a dependency of its own.
__self__resolve__SELF='shellops'

# CONST: The entries queued for the next round, as a struct array.
__self__resolve__QUEUE=""

# CONST: The dependencies resolved so far, the map the lock records.
__self__resolve__RESOLVED=""

# CONST: The path each resolved dependency was reached by, for a refusal to name: {<name>: "strata > shell-logs"}.
__self__resolve__PATHS=""

# CONST: The declaration whose entries are being queued, as a struct.
__self__resolve__DECLARED=""

# CONST: The scope the entries being queued get: run-time or dev-time.
__self__resolve__SCOPE=""

# CONST: The key an entry being queued pins its commit under: commit in imports.yaml, version in the git channel of tools.yaml.
__self__resolve__COMMIT_KEY=""

# CONST: The root of the repository being resolved.
__self__resolve__ROOT=""

# CONST: The entry whose pins are being queued, while its lock or its gitlinks are walked.
__self__resolve__PARENT=""

: <<'PUB_FUN'
Prints the git dependencies of the repository <root> as the lock records
them, fetching every tree into the repository's cache on the way. Fails,
saying which, when a tree cannot be fetched or a repository is reached at
two commits.

args:
  $1  The repository's root; $PROJ when omitted
PUB_FUN
self__resolve__git() {
  __self__resolve__ROOT="${1:-$PROJ}"
  __self__resolve__QUEUE="$(@arr)"
  __self__resolve__RESOLVED="$(@obj)"
  __self__resolve__PATHS="$(@obj)"
  self__pins__forget

  __self__resolve__queue_declared imports run-time || return 1
  __self__resolve__queue_declared tools dev-time || return 1

  while [ "$(@len "$__self__resolve__QUEUE")" -gt 0 ]; do
    __self__resolve__git__round="$__self__resolve__QUEUE"
    __self__resolve__QUEUE="$(@arr)"
    @foreach __self__resolve__take "$__self__resolve__git__round" || return 1
  done

  println "$__self__resolve__RESOLVED"
}

: <<'FUN'
Queues the entries the declaration <name> of the root makes, with the
scope <scope>: every entry of imports.yaml, and every entry of the git
channel of tools.yaml. A declaration the repository does not have queues
nothing.

args:
  $1  The declaration: imports or tools
  $2  The scope its entries get: run-time or dev-time
FUN
__self__resolve__queue_declared() {
  if ! @is_true "$(self__config__present "$1" "$__self__resolve__ROOT")"; then
    return 0
  fi
  __self__resolve__DECLARED="$(self__config__load "$1" "$__self__resolve__ROOT")" || return 1
  __self__resolve__COMMIT_KEY=commit
  if [ "$1" = tools ]; then
    __self__resolve__DECLARED="$(@get "$__self__resolve__DECLARED" '.git' "$(@obj)")"
    __self__resolve__COMMIT_KEY=version
  fi
  __self__resolve__SCOPE="$2"
  @foreach __self__resolve__queue_one "$(@keys "$__self__resolve__DECLARED")"
}

: <<'FUN'
@foreach callback: queues the declared entry of the wrapped name <name>,
pinned at the commit it names and fetched from the repository it names,
reached directly.

args:
  $1  The entry's name, wrapped
FUN
__self__resolve__queue_one() {
  __self__resolve__queue_one__name="$(@unwrap "$1")"
  __self__resolve__queue_one__declared="$(@get "$__self__resolve__DECLARED" ".\"$__self__resolve__queue_one__name\"")"
  __self__resolve__push "$(@obj \
    '.name' "$__self__resolve__queue_one__name" \
    '.commit' "$(@get "$__self__resolve__queue_one__declared" ".$__self__resolve__COMMIT_KEY" '')" \
    '.repository' "$(@get "$__self__resolve__queue_one__declared" '.repository' '')" \
    '.scope' "$__self__resolve__SCOPE" \
    '.via' '' \
    '.mount' '' \
    '.path' "$__self__resolve__queue_one__name"
  )"
}

: <<'FUN'
Appends the entry <entry> to the queue for the next round.

args:
  $1  The entry, as a struct
FUN
__self__resolve__push() {
  __self__resolve__QUEUE="$(@push "$__self__resolve__QUEUE" "$1")"
}

: <<'FUN'
@foreach callback: resolves one queued entry. Refuses a commit that
disagrees with one already resolved for the name, fetches the tree,
records the entry, and queues what a run-time dependency pins in turn.

args:
  $1  The entry, as a struct
FUN
__self__resolve__take() {
  __self__resolve__take__name="$(@get "$1" '.name')"
  __self__resolve__take__commit="$(@get "$1" '.commit' '')"
  __self__resolve__take__repository="$(@get "$1" '.repository' '')"
  __self__resolve__take__scope="$(@get "$1" '.scope')"
  __self__resolve__take__via="$(@get "$1" '.via' '')"
  __self__resolve__take__path="$(@get "$1" '.path')"

  if ! @defined "$__self__resolve__take__commit"; then
    error "$__self__resolve__take__path names no commit; a dependency is pinned at a commit (ADR 000050)"
    return 1
  fi

  if @defined "$(@get "$__self__resolve__RESOLVED" ".\"$__self__resolve__take__name\".commit" '')"; then
    __self__resolve__agree "$1"
    return
  fi

  __self__resolve__take__url="$(self__pins__url "$__self__resolve__ROOT" "$__self__resolve__take__name" "$__self__resolve__take__repository" "$__self__resolve__take__via")" || return 1
  git__trees__ensure "$(self__pins__cache "$__self__resolve__ROOT")" "$__self__resolve__take__name" "$__self__resolve__take__url" "$__self__resolve__take__commit" || return 1
  self__pins__remember "$__self__resolve__take__name" "$__self__resolve__take__url" "$__self__resolve__take__commit"

  __self__resolve__record "$1"

  if [ "$__self__resolve__take__scope" = run-time ]; then
    __self__resolve__queue_pins_of "$1"
  fi
}

: <<'FUN'
Succeeds quietly when the entry <entry> pins the name at the commit
already resolved for it, and fails naming both paths otherwise.

args:
  $1  The entry, as a struct
FUN
__self__resolve__agree() {
  __self__resolve__agree__name="$(@get "$1" '.name')"
  __self__resolve__agree__commit="$(@get "$1" '.commit')"
  __self__resolve__agree__path="$(@get "$1" '.path')"
  __self__resolve__agree__known="$(@get "$__self__resolve__RESOLVED" ".\"$__self__resolve__agree__name\".commit")"
  if [ "$__self__resolve__agree__known" = "$__self__resolve__agree__commit" ]; then
    return 0
  fi
  __self__resolve__agree__first="$(@get "$__self__resolve__PATHS" ".\"$__self__resolve__agree__name\"" '')"
  error "$__self__resolve__agree__name is pinned at two commits: $__self__resolve__agree__known by $__self__resolve__agree__first and $__self__resolve__agree__commit by $__self__resolve__agree__path; one commit of a repository loads per process (ADR 000050), so align the pins"
  return 1
}

: <<'FUN'
Records the entry <entry> on the map the lock takes: its commit and scope
always, and its repository, the dependency it was reached through and its
mount path when it has them. The path it was reached by is kept aside for
a refusal to name.

args:
  $1  The entry, as a struct
FUN
__self__resolve__record() {
  __self__resolve__record__name="$(@get "$1" '.name')"
  __self__resolve__record__repository="$(@get "$1" '.repository' '')"
  __self__resolve__record__via="$(@get "$1" '.via' '')"
  __self__resolve__record__mount="$(@get "$1" '.mount' '')"
  __self__resolve__record__path="$(@get "$1" '.path')"
  __self__resolve__record__entry="$(@obj '.commit' "$(@get "$1" '.commit')" '.scope' "$(@get "$1" '.scope')")"
  if @defined "$__self__resolve__record__repository"; then
    __self__resolve__record__entry="$(@set "$__self__resolve__record__entry" '.repository' "$__self__resolve__record__repository")"
  fi
  if @defined "$__self__resolve__record__via"; then
    __self__resolve__record__entry="$(@set "$__self__resolve__record__entry" '.via' "$__self__resolve__record__via")"
  fi
  if @defined "$__self__resolve__record__mount"; then
    __self__resolve__record__entry="$(@set "$__self__resolve__record__entry" '.mount' "$__self__resolve__record__mount")"
  fi
  __self__resolve__RESOLVED="$(@set "$__self__resolve__RESOLVED" ".\"$__self__resolve__record__name\"" "$__self__resolve__record__entry")"
  __self__resolve__PATHS="$(@set "$__self__resolve__PATHS" ".\"$__self__resolve__record__name\"" "$__self__resolve__record__path")"
}

: <<'FUN'
Queues what the run-time dependency of the entry <entry> pins in turn: the
run-time entries of its lock when it has one, and otherwise the submodules
it pins, except a vendored shellops.

args:
  $1  The entry, as a struct
FUN
__self__resolve__queue_pins_of() {
  __self__resolve__PARENT="$1"
  __self__resolve__queue_pins_of__tree="$(git__trees__dir "$(self__pins__cache "$__self__resolve__ROOT")" "$(@get "$1" '.name')" "$(@get "$1" '.commit')")"
  if @is_true "$(self__lock__present "$__self__resolve__queue_pins_of__tree")"; then
    __self__resolve__queue_lock_of "$__self__resolve__queue_pins_of__tree"
  else
    __self__resolve__queue_gitlinks_of "$__self__resolve__queue_pins_of__tree"
  fi
}

: <<'FUN'
Queues the run-time entries of the lock of the parent being walked, whose
tree stands at <tree>, each reached through it.

args:
  $1  The parent's tree
FUN
__self__resolve__queue_lock_of() {
  __self__resolve__queue_lock_of__git="$(self__dependencies__git "$1")"
  @foreach __self__resolve__queue_lock_entry "$(@keys "$__self__resolve__queue_lock_of__git")"
}

: <<'FUN'
@foreach callback: queues the lock entry of the wrapped name <name> of the
parent being walked, when it is run-time.

args:
  $1  The entry's name, wrapped
FUN
__self__resolve__queue_lock_entry() {
  __self__resolve__queue_lock_entry__name="$(@unwrap "$1")"
  __self__resolve__queue_lock_entry__entry="$(@get "$__self__resolve__queue_lock_of__git" ".\"$__self__resolve__queue_lock_entry__name\"")"
  if [ "$(@get "$__self__resolve__queue_lock_entry__entry" '.scope' '')" != run-time ]; then
    return 0
  fi
  __self__resolve__push "$(__self__resolve__child \
    "$__self__resolve__queue_lock_entry__name" \
    "$(@get "$__self__resolve__queue_lock_entry__entry" '.commit' '')" \
    "$(@get "$__self__resolve__queue_lock_entry__entry" '.repository' '')" \
    "$(@get "$__self__resolve__queue_lock_entry__entry" '.mount' '')"
  )"
}

: <<'FUN'
Queues the submodules the parent being walked pins, read from the gitlinks
beside its tree <tree> and named by its .gitmodules, each reached through
it and mounted at its path. A vendored shellops is left out: it is this
resolver, not a dependency.

args:
  $1  The parent's tree
FUN
__self__resolve__queue_gitlinks_of() {
  __self__resolve__queue_gitlinks_of__cache="$(self__pins__cache "$__self__resolve__ROOT")"
  __self__resolve__queue_gitlinks_of__name="$(@get "$__self__resolve__PARENT" '.name')"
  __self__resolve__queue_gitlinks_of__commit="$(@get "$__self__resolve__PARENT" '.commit')"
  __self__resolve__queue_gitlinks_of__gitlinks="$(git__trees__gitlinks \
    "$__self__resolve__queue_gitlinks_of__cache" \
    "$__self__resolve__queue_gitlinks_of__name" \
    "$__self__resolve__queue_gitlinks_of__commit"
  )"
  args__call_with_lines __self__resolve__queue_gitlinks "$__self__resolve__queue_gitlinks_of__gitlinks" "$1"
}

: <<'FUN'
Queues each of the gitlinks <gitlink...> of the parent being walked, whose
tree stands at <tree>.

args:
  $1  The parent's tree
  $@  The gitlinks, after it, each "<path> <commit>"
FUN
__self__resolve__queue_gitlinks() {
  __self__resolve__queue_gitlinks__tree="$1"
  shift
  for __self__resolve__queue_gitlinks__gitlink in "$@"; do
    __self__resolve__queue_gitlink "$__self__resolve__queue_gitlinks__tree" "$__self__resolve__queue_gitlinks__gitlink"
  done
}

: <<'FUN'
Queues one submodule of the parent being walked, whose tree stands at
<tree>: the gitlink "<path> <commit>", named after the repository its
.gitmodules entry points at, unless that is a vendored shellops.

args:
  $1  The parent's tree
  $2  The gitlink, "<path> <commit>"
FUN
__self__resolve__queue_gitlink() {
  __self__resolve__queue_gitlink__path="${2%% *}"
  __self__resolve__queue_gitlink__commit="${2#* }"
  __self__resolve__queue_gitlink__url="$(git__submodule_url "$1" "$__self__resolve__queue_gitlink__path")"
  if ! @defined "$__self__resolve__queue_gitlink__url"; then
    return 0
  fi
  __self__resolve__queue_gitlink__name="${__self__resolve__queue_gitlink__url##*/}"
  __self__resolve__queue_gitlink__name="${__self__resolve__queue_gitlink__name%.git}"
  if [ "$__self__resolve__queue_gitlink__name" = "$__self__resolve__SELF" ]; then
    return 0
  fi
  __self__resolve__push "$(__self__resolve__child \
    "$__self__resolve__queue_gitlink__name" \
    "$__self__resolve__queue_gitlink__commit" \
    "$__self__resolve__queue_gitlink__url" \
    "$__self__resolve__queue_gitlink__path"
  )"
}

: <<'FUN'
Prints the entry for a run-time dependency the parent being walked pins:
<name> at <commit>, fetched from <repository> and mounted at <mount> when
the parent pins it as a submodule, reached through the parent.

  __self__resolve__child shell-logs 7f3d... ../shell-logs.git shell/.logs
    ->  {"name":"shell-logs","commit":"7f3d...","repository":"../shell-logs.git","scope":"run-time","via":"strata","mount":"shell/.logs","path":"strata > shell-logs"}

args:
  $1  The name
  $2  The commit
  $3  The repository, as declared, or the empty string
  $4  The mount path, or the empty string
FUN
__self__resolve__child() {
  __self__resolve__child__parent="$(@get "$__self__resolve__PARENT" '.name')"
  @obj \
    '.name' "$1" \
    '.commit' "$2" \
    '.repository' "$3" \
    '.scope' run-time \
    '.via' "$__self__resolve__child__parent" \
    '.mount' "$4" \
    '.path' "$(@get "$__self__resolve__PARENT" '.path') > $1"
}
