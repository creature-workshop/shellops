#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
Promotion ladders: which rungs a repository's tags climb, what a tag at each
rung points to, and what each of those targets needs to be reached (ADRs
000019 and 000020). A target sits at a site, a place a reader is shown a
version, and the ladder names its sites and says what a target there is: on
shellops's own ladder a site is a set of forges and a target is the branches
there that move to the tag; on another it may be a datacenter and the
platform that deploys it. The kind carries a target's value as the ladder
wrote it and reads nothing into it; a consumer that moves branches reads a
branch list (lib/promotion/move.sh). A repository names the ladder it climbs
in its manifest, `promotion`, and climbs the default when it names none.

A ladder is a plugin of kind promotion (lib/kinds/api.sh says how a kind
loads), a file named <name>.promotion.op.sh defining @promotion.<name>() with
these roles:

  @summary          The ladder in one line. This is what a listing prints.
  @targets <rung>   What a tag at <rung> points to: a struct object keyed by
                    site, each site's value what a target there needs, as the
                    ladder defines it. An empty object for a rung that moves
                    nothing. Fails for a rung the ladder does not climb, so
                    the rungs are exactly what @targets answers.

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
keyed by site, each site's value as the ladder wrote it. Fails when the
ladder does not climb the rung.

  promotion_targets default rc  ->  {"internal": ["staging", "preview"], "staging": ["main"], "public": ["preview"]}

Usage: promotion_targets <name> <rung>
DOC
promotion_targets() {
  kinds_call promotion "$1" targets "$2"
}

: <<'DOC'
Prints what a tag at <rung> points to at <site> on the ladder <name>, as the
ladder wrote it, or the struct null when the rung points at nothing there.
Fails when the ladder does not climb the rung.

  promotion_target default rc internal  ->  ["staging", "preview"]
  promotion_target default rc mirror    ->  null

Usage: promotion_target <name> <rung> <site>
DOC
promotion_target() {
  __promotion_target__targets="$(promotion_targets "$1" "$2")" || return 1

  @get "$__promotion_target__targets" ".$3" "$(@null)"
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
