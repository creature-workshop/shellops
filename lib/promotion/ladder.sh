#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
Ladders: the rungs a repository climbs and what a tag at each rung moves at
each site (ADRs 000019 and 000020). A site is a place a rung's refs are shown
and is the ladder's own to name: a forge, a deployment, a store. A repository
names the ladder it climbs in its manifest, `ladder`, and climbs the default
when it names none.

A ladder is a plugin of kind ladder (lib/kinds/api.sh says how a kind
loads), a file named <name>.ladder.op.sh defining @ladder.<name>() with
these roles:

  @summary                  The ladder in one line. This is what a listing
                            prints.
  @rungs                    The rungs, lowest first, as a struct array. The
                            last is what a clean version sits on.
  @branches <site>          What a reader at <site> is shown: the branches
                            there and, for each, the lowest rung it shows.
                            A branch mapped to rc is moved to every rc and
                            stable tag as it lands and never to a lower one
                            (ADR 000020: a branch names a rung). A struct
                            object keyed by branch, in the order they move;
                            empty when the site shows none. The sites are
                            the ladder's own names.

Importing this module loads every ladder under lib/.
DOC

__ladder__DIR="$SHELLOPS_DIR/lib/promotion"
__ladder__ROLES="summary rungs branches"
__ladder__REQUIRED="rungs branches"

: <<'DOC'
Loads and registers the ladder <name>, whose plugin file has been imported.
See kinds_load.
DOC
ladder_load() {
  kinds_load ladder "$1" "$__ladder__ROLES" "$__ladder__REQUIRED"
}

: <<'DOC'
Finds and loads every ladder under <root>. See kinds_scan.
DOC
ladder_load_ladders() {
  kinds_scan ladder "$1" "$__ladder__ROLES" "$__ladder__REQUIRED"
}

: <<'DOC'
Prints the names of every ladder, as a struct array, in load order.
DOC
ladder_names() {
  kinds_names ladder
}

: <<'DOC'
Prints the ladder <name>'s @summary, one line.
DOC
ladder_summary() {
  kinds_call ladder "$1" summary
}

: <<'DOC'
Prints the rungs of the ladder <name>, lowest first, as a struct array.

  ladder_rungs default  ->  ["dev", "alpha", "beta", "rc", "stable"]
DOC
ladder_rungs() {
  kinds_call ladder "$1" rungs
}

: <<'DOC'
Prints the branches a reader at <site> is shown on the ladder <name> and,
for each, the lowest rung it shows, as a struct object keyed by branch in
the order they move. Fails when
the ladder does not know the site.

  ladder_branches default box  ->  {"staging": "beta", "preview": "rc", "released": "stable"}

Usage: ladder_branches <name> <site>
DOC
ladder_branches() {
  kinds_call ladder "$1" branches "$2"
}

: <<'DOC'
Prints the branches at <site> that a tag at <rung> moves on the ladder
<name>: every branch there naming a rung at or below it, in the order the
site lists them, as a struct array. Fails when the ladder has no such rung
or does not know the site.

  ladder_moves default box rc  ->  ["staging", "preview"]

Usage: ladder_moves <name> <site> <rung>
DOC
ladder_moves() {
  ladder_rank "$1" "$3" >/dev/null || return 1
  __ladder_moves__branches="$(ladder_branches "$1" "$2")" || return 1
  __ladder_moves__rungs="$(ladder_rungs "$1")" || return 1

  @jq "$__ladder__DIR/moves.jq" "$__ladder_moves__branches" \
    --argjson rungs "$__ladder_moves__rungs" \
    --arg rung "$3"
}

: <<'DOC'
Prints where <rung> sits on the ladder <name>, the lowest rung at 0, so one
rung can be compared with another. Fails, naming the ladder's rungs, when the
ladder has no such rung.

  ladder_rank default beta  ->  2

Usage: ladder_rank <name> <rung>
DOC
ladder_rank() {
  __ladder_rank__rungs="$(ladder_rungs "$1")" || return 1
  __ladder_rank__found="$(@reducei __ladder__rank_of "$__ladder_rank__rungs" -1 "$2")"

  if [ "$__ladder_rank__found" -lt 0 ]; then
    error "The ladder $1 has no rung '$2'; its rungs are $(@join "$__ladder_rank__rungs" ', ')."
    return 1
  fi

  printf '%s\n' "$__ladder_rank__found"
}

: <<'DOC'
@reducei callback: the index of the wrapped rung <element> when it is <rung>
and none has matched yet, else the accumulator as it stands.

  $1 accumulator   $2 element   $3 index   $4 rung
DOC
__ladder__rank_of() {
  if [ "$1" -ge 0 ]; then
    printf '%s\n' "$1"
  elif [ "$(@unwrap "$2")" = "$4" ]; then
    printf '%s\n' "$3"
  else
    printf '%s\n' "$1"
  fi
}

: <<'DOC'
Prints the rung of the ladder <name> that <version> sits on: its prerelease
channel, or the ladder's top rung for a clean version. Fails when the version
does not parse or its channel is no rung of the ladder.

  ladder_rung_of_version default 1.2.0-rc.3  ->  rc
  ladder_rung_of_version default 1.2.0       ->  stable

Usage: ladder_rung_of_version <name> <version>
DOC
ladder_rung_of_version() {
  __ladder_rung_of_version__parsed="$(parse_version "$2")" || return 1
  __ladder_rung_of_version__rung="$(@get "$__ladder_rung_of_version__parsed" '.pre_type' '')"

  if ! @defined "$__ladder_rung_of_version__rung"; then
    __ladder_rung_of_version__rung="$(@unwrap "$(@last "$(ladder_rungs "$1")")")"
  fi

  ladder_rank "$1" "$__ladder_rung_of_version__rung" >/dev/null || return 1
  printf '%s\n' "$__ladder_rung_of_version__rung"
}

: <<'DOC'
Prints one line per ladder: its name and its summary.
DOC
ladder_describe() {
  @foreach __ladder__describe "$(ladder_names)"
}

: <<'DOC'
@foreach callback: prints the listing line for the wrapped ladder <name>.
DOC
__ladder__describe() {
  __ladder__describe__name="$(@unwrap "$1")"
  printf '%-12s %s\n' \
    "$__ladder__describe__name" \
    "$(ladder_summary "$__ladder__describe__name")"
}

ladder_load_ladders "$SHELLOPS_DIR/lib"
