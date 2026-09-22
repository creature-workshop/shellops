# lib/sites/api.sh (module)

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

## Public functions

### `sites_load`

Loads and registers the site plugin <name>, whose file has been imported.
See kinds_load.

### `sites_load_sites`

Finds and loads every site plugin under <root>. See kinds_scan.

### `sites_names`

Prints the names of every site plugin, as a struct array, in load order.

### `sites_summary`

Prints the site plugin <name>'s @summary, one line.

### `sites_is_kinded`

Prints true when <site> names a kind, false for an inert site that names
none.

  sites_is_kinded '{"kind": "forges", "forges": []}'  ->  true
  sites_is_kinded '{"approvers": ["sre"]}'            ->  false

Usage: sites_is_kinded <site>

### `sites_kind_of`

Prints the kind of <site>: the plugin its `.kind` names. Fails when the
site names none, or one no plugin is registered under.

  sites_kind_of '{"kind": "forges", "forges": []}'  ->  forges

Usage: sites_kind_of <site>

### `sites_stage`

Puts <sha> where the site <site>, named <name> on the ladder, runs a
candidate, through the plugin the site's kind names. Non-zero when the
site names no known kind or the candidate cannot be staged.

Usage: sites_stage <name> <site> <sha>

### `sites_prove`

Prints the verdicts of the site <site>, named <name> on the ladder, on the
candidate <sha>, through the plugin the site's kind names: a struct array
of {name, state, url}. Non-zero when the site names no known kind or could
not be asked.

Usage: sites_prove <name> <site> <sha>

### `sites_reach`

Makes <commit>, which <tag> records, what the site <site>, named <name> on
the ladder, shows, with <targets> reached there, through the plugin the
site's kind names. Non-zero when the site names no known kind or any part
is refused.

Usage: sites_reach <name> <site> <tag> <commit> <targets>

### `sites_describe`

Prints one line per site plugin: its name and its summary.

## Private functions

- `__sites__describe`

