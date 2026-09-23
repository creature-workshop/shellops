#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

: <<'MODULE'
Targets: the things a promoted commit is put on. A ladder (lib/promotion/
api.sh) says which targets a tag at a rung points to at each site; a target
plugin says how a commit reaches one of its kind. A target is a struct whose
`.kind` names the plugin and whose other fields are what that plugin reads:
a forge-branch target is a branch on a forge, a datacenter target on another
ladder is a region and a platform. The kind reads `.kind` and nothing else;
what a target's fields are, and whether it carries them, is the plugin's.

A target plugin is a plugin of kind target (lib/kinds/api.sh says how a kind
loads), a file named <name>.target.op.sh defining @target.<name>() with
these roles:

  @summary                 The kind of target in one line. This is what a
                           listing prints.
  @reach <target> <commit> Makes <commit> what <target> shows. Prints
                           nothing; the log says what happened. Fails,
                           saying why, when the target lacks a field it
                           needs or cannot be reached.

Importing this module loads every target plugin under lib/.
MODULE

__targets__ROLES="summary reach"
__targets__REQUIRED="reach"

: <<'PUB_FUN'
Loads and registers the target plugin <name>, whose file has been imported.
See kinds__load.
PUB_FUN
targets__load() {
  kinds__load target "$1" "$__targets__ROLES" "$__targets__REQUIRED"
}

: <<'PUB_FUN'
Finds and loads every target plugin under <root>. See kinds__scan.
PUB_FUN
targets__load_targets() {
  kinds__scan target "$1" "$__targets__ROLES" "$__targets__REQUIRED"
}

: <<'PUB_FUN'
Prints the names of every target plugin, as a struct array, in load order.
PUB_FUN
targets__names() {
  kinds__names target
}

: <<'PUB_FUN'
Prints the target plugin <name>'s @summary, one line.
PUB_FUN
targets__summary() {
  kinds__call target "$1" summary
}

: <<'PUB_FUN'
Prints the kind of <target>: the plugin its `.kind` names. Fails when the
target names none, or one no plugin is registered under.

  targets__kind_of '{"kind": "forge-branch", "branch": "staging"}'  ->  forge-branch

Usage: targets__kind_of <target>
PUB_FUN
targets__kind_of() {
  __targets__kind_of__kind="$(@get "$1" '.kind' '')"

  if ! @defined "$__targets__kind_of__kind"; then
    error "target: a target names its kind, and this one does not: $1"
    return 1
  fi

  kinds__require_known target "$__targets__kind_of__kind" || return 1
  printf '%s\n' "$__targets__kind_of__kind"
}

: <<'PUB_FUN'
Makes <commit> what <target> shows, through the plugin the target's kind
names. Non-zero when the target names no known kind or cannot be reached.

Usage: targets__reach <target> <commit>
PUB_FUN
targets__reach() {
  __targets__reach__kind="$(targets__kind_of "$1")" || return 1

  kinds__call target "$__targets__reach__kind" reach "$1" "$2"
}

: <<'PUB_FUN'
Reaches every target in <targets>, a struct array, with <commit>, in order;
one that cannot be reached stops the ones after it. Non-zero when any is
refused. An empty array is reached at once.

Usage: targets__reach_all <targets> <commit>
PUB_FUN
targets__reach_all() {
  __targets__reach_all__refused="$(@any __targets__refused "$1" "$2")"

  @is_false "$__targets__reach_all__refused"
}

: <<'FUN'
@any predicate: reaches the wrapped target <element> with <commit>, and
succeeds when it was refused, so the walk stops at the first refusal.

  $1 element   $2 commit
FUN
__targets__refused() {
  ! targets__reach "$(@unwrap "$1")" "$2"
}

: <<'PUB_FUN'
Prints one line per target plugin: its name and its summary.
PUB_FUN
targets__describe() {
  @foreach __targets__describe "$(targets__names)"
}

: <<'FUN'
@foreach callback: prints the listing line for the wrapped plugin <name>.
FUN
__targets__describe() {
  __targets__describe__name="$(@unwrap "$1")"
  printf '%-12s %s\n' \
    "$__targets__describe__name" \
    "$(targets__summary "$__targets__describe__name")"
}

targets__load_targets "$SHELLOPS_DIR/lib"
