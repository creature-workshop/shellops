#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

: <<'MODULE'
Deployment sites: the places a promotion ladder puts a version. A ladder
(lib/promotion/api.sh) declares its sites and says which targets a tag at a
rung points to at each. A site plugin says what a site of its kind does
with a candidate before the tag exists, and what it does with the tag once
it does. A site is a struct whose `.kind` names the plugin and whose other
fields are what that plugin reads: a forges site is a set of forges, each
reached by a remote; a site of another kind may be a staging deployment
that proves a candidate with its own checks. The kind reads `.kind` and
nothing else. A site that names no kind is inert: no candidate is proven
there, and a release reaches its targets as the ladder wrote them.

A site plugin is a plugin of kind site (lib/kinds/api.sh says how a kind
loads), a file named <name>.site.op.sh defining @site.<name>() with these
roles, each given the site's name on the ladder and the site itself:

  @summary                    The kind of site in one line.
  @stage <name> <site> <sha>  Puts <sha> where the site runs a candidate.
                              Prints nothing. Fails, saying why, when it
                              cannot.
  @prove <name> <site> <sha>  Waits for the site's verdicts on <sha> and
                              prints them: a struct array of {name, state,
                              url}, one per run the site made, empty for a
                              site that ran nothing. A state is success,
                              failure, none for a run that never happened,
                              or unanswered for one that could not be
                              waited for. Fails only when the site could
                              not be asked at all.
  @reach <name> <site> <tag> <commit> <targets>
                              Makes <commit>, which <tag> records, what the
                              site shows: the tag wherever the site keeps
                              one, then each of <targets> reached with the
                              commit through the target kind
                              (lib/targets/api.sh). Prints nothing. Fails,
                              saying why, when any part is refused.

Importing this module loads every site plugin under lib/.
MODULE

__sites__ROLES="summary stage prove reach"
__sites__REQUIRED="stage prove reach"

: <<'PUB_FUN'
Loads and registers the site plugin <name>, whose file has been imported.
See kinds__load.
PUB_FUN
sites__load() {
  kinds__load site "$1" "$__sites__ROLES" "$__sites__REQUIRED"
}

: <<'PUB_FUN'
Finds and loads every site plugin under <root>. See kinds__scan.
PUB_FUN
sites__load_sites() {
  kinds__scan site "$1" "$__sites__ROLES" "$__sites__REQUIRED"
}

: <<'PUB_FUN'
Prints the names of every site plugin, as a struct array, in load order.
PUB_FUN
sites__names() {
  kinds__names site
}

: <<'PUB_FUN'
Prints the site plugin <name>'s @summary, one line.
PUB_FUN
sites__summary() {
  kinds__call site "$1" summary
}

: <<'PUB_FUN'
Prints true when <site> names a kind, false for an inert site that names
none.

  sites__is_kinded '{"kind": "forges", "forges": []}'  ->  true
  sites__is_kinded '{"approvers": ["sre"]}'            ->  false

Usage: sites__is_kinded <site>
PUB_FUN
sites__is_kinded() {
  @succeeds @defined "$(@get "$1" '.kind' '')"
}

: <<'PUB_FUN'
Prints the kind of <site>: the plugin its `.kind` names. Fails when the
site names none, or one no plugin is registered under.

  sites__kind_of '{"kind": "forges", "forges": []}'  ->  forges

Usage: sites__kind_of <site>
PUB_FUN
sites__kind_of() {
  __sites__kind_of__kind="$(@get "$1" '.kind' '')"

  if ! @defined "$__sites__kind_of__kind"; then
    error "site: a site names its kind, and this one does not: $1"
    return 1
  fi

  kinds__require_known site "$__sites__kind_of__kind" || return 1
  printf '%s\n' "$__sites__kind_of__kind"
}

: <<'PUB_FUN'
Puts <sha> where the site <site>, named <name> on the ladder, runs a
candidate, through the plugin the site's kind names. Non-zero when the
site names no known kind or the candidate cannot be staged.

Usage: sites__stage <name> <site> <sha>
PUB_FUN
sites__stage() {
  __sites__stage__kind="$(sites__kind_of "$2")" || return 1

  kinds__call site "$__sites__stage__kind" stage "$1" "$2" "$3"
}

: <<'PUB_FUN'
Prints the verdicts of the site <site>, named <name> on the ladder, on the
candidate <sha>, through the plugin the site's kind names: a struct array
of {name, state, url}. Non-zero when the site names no known kind or could
not be asked.

Usage: sites__prove <name> <site> <sha>
PUB_FUN
sites__prove() {
  __sites__prove__kind="$(sites__kind_of "$2")" || return 1

  kinds__call site "$__sites__prove__kind" prove "$1" "$2" "$3"
}

: <<'PUB_FUN'
Makes <commit>, which <tag> records, what the site <site>, named <name> on
the ladder, shows, with <targets> reached there, through the plugin the
site's kind names. Non-zero when the site names no known kind or any part
is refused.

Usage: sites__reach <name> <site> <tag> <commit> <targets>
PUB_FUN
sites__reach() {
  __sites__reach__kind="$(sites__kind_of "$2")" || return 1

  kinds__call site "$__sites__reach__kind" reach "$1" "$2" "$3" "$4" "$5"
}

: <<'PUB_FUN'
Prints one line per site plugin: its name and its summary.
PUB_FUN
sites__describe() {
  @foreach __sites__describe "$(sites__names)"
}

: <<'FUN'
@foreach callback: prints the listing line for the wrapped plugin <name>.
FUN
__sites__describe() {
  __sites__describe__name="$(@unwrap "$1")"
  printf '%-12s %s\n' \
    "$__sites__describe__name" \
    "$(sites__summary "$__sites__describe__name")"
}

sites__load_sites "$SHELLOPS_DIR/lib"
