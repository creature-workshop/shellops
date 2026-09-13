#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
Promotion ladders: what a tag at each rung points to, at each site (ADRs
000019 and 000020). A site is a place a reader is shown a version and is the
ladder's own to name: a forge, a deployment, a store. A repository names the
ladder it climbs in its manifest, `promotion`, and climbs the default when it
names none.

A ladder is a plugin of kind promotion (lib/kinds/api.sh says how a kind
loads), a file named <name>.promotion.op.sh defining @promotion.<name>() with
these roles:

  @summary          The ladder in one line. This is what a listing prints.
  @targets <rung>   What a tag at <rung> points to: a struct object keyed by
                    site, each an array of the branches there that move to
                    the tag, in the order they move. An empty object for a
                    rung that moves nothing. Fails for a rung the ladder does
                    not climb, so the rungs are exactly what @targets answers.

A ladder carries no order of its rungs: a prerelease sits on its channel and
a clean version on stable, the versions library's word for it.

Importing this module loads every ladder under lib/.
DOC

__promotion__ROLES="summary targets"
__promotion__REQUIRED="targets"
__promotion__STABLE="stable"

: <<'DOC'
Loads and registers the ladder <name>, whose plugin file has been imported.
See kinds_load.
DOC
promotion_load() {
  kinds_load promotion "$1" "$__promotion__ROLES" "$__promotion__REQUIRED"
}

: <<'DOC'
Finds and loads every ladder under <root>. See kinds_scan.
DOC
promotion_load_ladders() {
  kinds_scan promotion "$1" "$__promotion__ROLES" "$__promotion__REQUIRED"
}

: <<'DOC'
Prints the names of every ladder, as a struct array, in load order.
DOC
promotion_names() {
  kinds_names promotion
}

: <<'DOC'
Prints the ladder <name>'s @summary, one line.
DOC
promotion_summary() {
  kinds_call promotion "$1" summary
}

: <<'DOC'
Prints what a tag at <rung> points to on the ladder <name>: a struct object
keyed by site, each the branches there that move, in order. Fails when the
ladder does not climb the rung.

  promotion_targets default rc  ->  {"box": ["staging", "preview"], "staging": ["main"], "public": ["preview"]}

Usage: promotion_targets <name> <rung>
DOC
promotion_targets() {
  kinds_call promotion "$1" targets "$2"
}

: <<'DOC'
Prints the branches at <site> that a tag at <rung> moves on the ladder
<name>, in the order they move, as a struct array; empty when the rung
points at nothing there. Fails when the ladder does not climb the rung.

  promotion_moves default box rc  ->  ["staging", "preview"]

Usage: promotion_moves <name> <site> <rung>
DOC
promotion_moves() {
  __promotion_moves__targets="$(promotion_targets "$1" "$3")" || return 1

  @get "$__promotion_moves__targets" ".$2" "$(@arr)"
}

: <<'DOC'
Prints the rung <version> sits on: its prerelease channel, or stable for a
clean version. Fails when the version does not parse. Whether a ladder climbs
that rung is the ladder's to say, through @targets.

  promotion_rung_of_version 1.2.0-rc.3  ->  rc
  promotion_rung_of_version 1.2.0       ->  stable

Usage: promotion_rung_of_version <version>
DOC
promotion_rung_of_version() {
  __promotion_rung_of_version__parsed="$(parse_version "$1")" || return 1
  __promotion_rung_of_version__rung="$(@get "$__promotion_rung_of_version__parsed" '.pre_type' '')"

  if @defined "$__promotion_rung_of_version__rung"; then
    printf '%s\n' "$__promotion_rung_of_version__rung"
  else
    printf '%s\n' "$__promotion__STABLE"
  fi
}

: <<'DOC'
Prints one line per ladder: its name and its summary.
DOC
promotion_describe() {
  @foreach __promotion__describe "$(promotion_names)"
}

: <<'DOC'
@foreach callback: prints the listing line for the wrapped ladder <name>.
DOC
__promotion__describe() {
  __promotion__describe__name="$(@unwrap "$1")"
  printf '%-12s %s\n' \
    "$__promotion__describe__name" \
    "$(promotion_summary "$__promotion__describe__name")"
}

promotion_load_ladders "$SHELLOPS_DIR/lib"
