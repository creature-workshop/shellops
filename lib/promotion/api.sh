#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/bump/api.sh" \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
Promotion ladders: which rungs a repository's tags climb, what a tag at each
rung points to, and what each site is made of (ADRs 000019 and 000020). A
target sits at a site, a place a reader is shown a version, and a site holds
as many targets as the ladder puts there, each a struct whose `.kind` names
a target plugin (lib/targets/api.sh) and whose other fields are what that
plugin reads: on shellops's own ladder a site is a set of forges and its
targets are forge-branch ones, the branches there that move to the tag; on
another a site may be a region and its target a datacenter to deploy to.
The kind carries a target as the ladder wrote it and reads nothing into it;
reaching one is the target kind's. A repository declares the ladder it
climbs in its manifest, `promotion`, and climbs the default when it declares
none: staging, preview and released on its own forge. A ladder of its own
lives with its own scripts, `.scripts/<name>.promotion.op.sh`.

A ladder is a plugin of kind promotion (lib/kinds/api.sh says how a kind
loads), a file named <name>.promotion.op.sh defining @promotion.<name>() with
these roles:

  @summary          The ladder in one line. This is what a listing prints.
  @sites            What a deployment at each site is made of: a struct
                    object keyed by site, each site's value what reaching it
                    needs, as the ladder defines it. Optional; a ladder that
                    leaves it out declares no sites.
  @targets <rung>   What a tag at <rung> points to: a struct object keyed by
                    site, each site's value a struct array of targets, in the
                    order they are reached. An empty object for a rung that
                    reaches nothing. Fails for a rung the ladder does not
                    climb, so the rungs are exactly what @targets answers.

A ladder carries no order of its rungs: a prerelease sits on its channel and
a clean version on stable, the versions library's word for it.

Importing this module loads every ladder under lib/ and, when the project
has one, every ladder under its .scripts/.
MODULE

__promotion__ROLES="summary sites targets"
__promotion__REQUIRED="targets"
__promotion__STABLE="stable"
__promotion__RUNG_SITES="$SHELLOPS_DIR/lib/promotion/rung_sites.jq"

: <<'PUB_FUN'
Loads and registers the ladder <name>, whose plugin file has been imported.
See kinds__load.
PUB_FUN
promotion__load() {
  kinds__load promotion "$1" "$__promotion__ROLES" "$__promotion__REQUIRED"
}

: <<'PUB_FUN'
Finds and loads every ladder under <root>. See kinds__scan.
PUB_FUN
promotion__load_ladders() {
  kinds__scan promotion "$1" "$__promotion__ROLES" "$__promotion__REQUIRED"
}

: <<'PUB_FUN'
Prints the names of every ladder, as a struct array, in load order.
PUB_FUN
promotion__names() {
  kinds__names promotion
}

: <<'PUB_FUN'
Prints the ladder <name>'s @summary, one line.
PUB_FUN
promotion__summary() {
  kinds__call promotion "$1" summary
}

: <<'PUB_FUN'
Prints what a tag at <rung> points to on the ladder <name>: a struct object
keyed by site, each site's value the targets there as the ladder wrote them.
Fails when the ladder does not climb the rung.

  promotion__targets default beta  ->  {"internal": [{"kind": "forge-branch", "branch": "staging"}], "staging": [{"kind": "forge-branch", "branch": "main"}]}

Usage: promotion__targets <name> <rung>
PUB_FUN
promotion__targets() {
  kinds__call promotion "$1" targets "$2"
}

: <<'PUB_FUN'
Prints the targets a tag at <rung> points to at <site> on the ladder <name>,
a struct array in the order they are reached, empty when the rung points at
nothing there. Fails when the ladder does not climb the rung.

  promotion__targets_at default rc internal  ->  [{"kind": "forge-branch", "branch": "staging"}, {"kind": "forge-branch", "branch": "preview"}]
  promotion__targets_at default rc mirror    ->  []

Usage: promotion__targets_at <name> <rung> <site>
PUB_FUN
promotion__targets_at() {
  __promotion__targets_at__targets="$(promotion__targets "$1" "$2")" || return 1

  @get "$__promotion__targets_at__targets" ".$3" "$(@arr)"
}

: <<'PUB_FUN'
Prints the sites a tag at <rung> points at on the ladder <name>: a struct
array of site names in the order the ladder wrote them, empty for a rung
that points at nothing. Fails when the ladder does not climb the rung.

  promotion__rung_sites shellops beta  ->  ["internal", "staging"]
  promotion__rung_sites shellops dev   ->  []

Usage: promotion__rung_sites <name> <rung>
PUB_FUN
promotion__rung_sites() {
  __promotion__rung_sites__targets="$(promotion__targets "$1" "$2")" || return 1

  @jq "$__promotion__RUNG_SITES" "$__promotion__rung_sites__targets"
}

: <<'PUB_FUN'
Prints the sites of the ladder <name>: a struct object keyed by site, each
site's value as the ladder wrote it, or an empty object for a ladder that
declares none. Fails for a ladder no plugin is registered under.

  promotion__sites default  ->  {"forge": {"kind": "forges", "forges": [{"remote": "origin"}]}}
  promotion__sites cloud    ->  {"staging": {"approvers": ["sre"]}, "production": {"approvers": ["sre", "cto"]}}
  promotion__sites short    ->  {}

Usage: promotion__sites <name>
PUB_FUN
promotion__sites() {
  __promotion__sites__answers="$(kinds__answers promotion "$1" sites)" || return 1

  if @is_true "$__promotion__sites__answers"; then
    kinds__call promotion "$1" sites
  else
    @obj
  fi
}

: <<'PUB_FUN'
Prints what a deployment at <site> is made of on the ladder <name>, as the
ladder wrote it, or the struct null for a site the ladder does not declare.

  promotion__site default forge   ->  {"kind": "forges", "forges": [{"remote": "origin"}]}
  promotion__site default mirror  ->  null

Usage: promotion__site <name> <site>
PUB_FUN
promotion__site() {
  __promotion__site__sites="$(promotion__sites "$1")" || return 1

  @get "$__promotion__site__sites" ".$2" "$(@null)"
}

: <<'PUB_FUN'
Prints the rung <version> sits on: its prerelease channel, or stable for a
clean version. Fails when the version does not parse. Whether a ladder climbs
that rung is the ladder's to say, through @targets.

  promotion__rung_of_version 1.2.0-rc.3  ->  rc
  promotion__rung_of_version 1.2.0       ->  stable

Usage: promotion__rung_of_version <version>
PUB_FUN
promotion__rung_of_version() {
  __promotion__rung_of_version__parsed="$(versions__parse_version "$1")" || return 1
  __promotion__rung_of_version__rung="$(@get "$__promotion__rung_of_version__parsed" '.pre_type' '')"

  if @defined "$__promotion__rung_of_version__rung"; then
    printf '%s\n' "$__promotion__rung_of_version__rung"
  else
    printf '%s\n' "$__promotion__STABLE"
  fi
}

: <<'PUB_FUN'
Prints the branch a hop to <version> is opened from. The version is in the
name because the merge guard reads a promotion's version off its branch.

  promotion__hop_branch 1.2.0-alpha.1  ->  promote/1.2.0-alpha.1

Usage: promotion__hop_branch <version>
PUB_FUN
promotion__hop_branch() {
  printf 'promote/%s\n' "$1"
}

: <<'PUB_FUN'
Prints true when the hop to <version> is the release pipeline's, its rung at
or below the one manifest.json's auto-promote-until names (ADR 000033), and
false when a person opens it. Fails when the version does not parse or the
manifest names a value the ladder does not rank.

  <auto-promote-until: rc>  promotion__hop_is_automatic 1.2.0-rc.1  ->  true
  <auto-promote-until: rc>  promotion__hop_is_automatic 1.2.0       ->  false

Usage: promotion__hop_is_automatic <version>
PUB_FUN
promotion__hop_is_automatic() {
  __promotion__hop_is_automatic__rung="$(promotion__rung_of_version "$1")" || return 1

  bump__rung_is_automatic "$__promotion__hop_is_automatic__rung"
}

: <<'PUB_FUN'
Prints one line per ladder: its name and its summary.
PUB_FUN
promotion__describe() {
  @foreach __promotion__describe "$(promotion__names)"
}

: <<'FUN'
@foreach callback: prints the listing line for the wrapped ladder <name>.
FUN
__promotion__describe() {
  __promotion__describe__name="$(@unwrap "$1")"
  printf '%-12s %s\n' \
    "$__promotion__describe__name" \
    "$(promotion__summary "$__promotion__describe__name")"
}

: <<'FUN'
Loads the project's own ladders, the ones under its .scripts/, when it has
any. See promotion__load_ladders.
FUN
__promotion__load_project_ladders() {
  if [ -d "${PROJ:-}/.scripts" ]; then
    promotion__load_ladders "$PROJ/.scripts"
  fi
}

promotion__load_ladders "$SHELLOPS_DIR/lib"
__promotion__load_project_ladders
