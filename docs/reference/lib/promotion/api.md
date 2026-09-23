# lib/promotion/api.sh (module)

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

## Public functions

### `promotion__load`

Loads and registers the ladder <name>, whose plugin file has been imported.
See kinds__load.

### `promotion__load_ladders`

Finds and loads every ladder under <root>. See kinds__scan.

### `promotion__names`

Prints the names of every ladder, as a struct array, in load order.

### `promotion__summary`

Prints the ladder <name>'s @summary, one line.

### `promotion__targets`

Prints what a tag at <rung> points to on the ladder <name>: a struct object
keyed by site, each site's value the targets there as the ladder wrote them.
Fails when the ladder does not climb the rung.

  promotion__targets default beta  ->  {"internal": [{"kind": "forge-branch", "branch": "staging"}], "staging": [{"kind": "forge-branch", "branch": "main"}]}

Usage: promotion__targets <name> <rung>

### `promotion__targets_at`

Prints the targets a tag at <rung> points to at <site> on the ladder <name>,
a struct array in the order they are reached, empty when the rung points at
nothing there. Fails when the ladder does not climb the rung.

  promotion__targets_at default rc internal  ->  [{"kind": "forge-branch", "branch": "staging"}, {"kind": "forge-branch", "branch": "preview"}]
  promotion__targets_at default rc mirror    ->  []

Usage: promotion__targets_at <name> <rung> <site>

### `promotion__rung_sites`

Prints the sites a tag at <rung> points at on the ladder <name>: a struct
array of site names in the order the ladder wrote them, empty for a rung
that points at nothing. Fails when the ladder does not climb the rung.

  promotion__rung_sites shellops beta  ->  ["internal", "staging"]
  promotion__rung_sites shellops dev   ->  []

Usage: promotion__rung_sites <name> <rung>

### `promotion__sites`

Prints the sites of the ladder <name>: a struct object keyed by site, each
site's value as the ladder wrote it, or an empty object for a ladder that
declares none. Fails for a ladder no plugin is registered under.

  promotion__sites default  ->  {"forge": {"kind": "forges", "forges": [{"remote": "origin"}]}}
  promotion__sites cloud    ->  {"staging": {"approvers": ["sre"]}, "production": {"approvers": ["sre", "cto"]}}
  promotion__sites short    ->  {}

Usage: promotion__sites <name>

### `promotion__site`

Prints what a deployment at <site> is made of on the ladder <name>, as the
ladder wrote it, or the struct null for a site the ladder does not declare.

  promotion__site default forge   ->  {"kind": "forges", "forges": [{"remote": "origin"}]}
  promotion__site default mirror  ->  null

Usage: promotion__site <name> <site>

### `promotion__rung_of_version`

Prints the rung <version> sits on: its prerelease channel, or stable for a
clean version. Fails when the version does not parse. Whether a ladder climbs
that rung is the ladder's to say, through @targets.

  promotion__rung_of_version 1.2.0-rc.3  ->  rc
  promotion__rung_of_version 1.2.0       ->  stable

Usage: promotion__rung_of_version <version>

### `promotion__hop_branch`

Prints the branch a hop to <version> is opened from. The version is in the
name because the merge guard reads a promotion's version off its branch.

  promotion__hop_branch 1.2.0-alpha.1  ->  promote/1.2.0-alpha.1

Usage: promotion__hop_branch <version>

### `promotion__hop_is_automatic`

Prints true when the hop to <version> is the release pipeline's, its rung at
or below the one manifest.json's auto-promote-until names (ADR 000033), and
false when a person opens it. Fails when the version does not parse or the
manifest names a value the ladder does not rank.

  <auto-promote-until: rc>  promotion__hop_is_automatic 1.2.0-rc.1  ->  true
  <auto-promote-until: rc>  promotion__hop_is_automatic 1.2.0       ->  false

Usage: promotion__hop_is_automatic <version>

### `promotion__describe`

Prints one line per ladder: its name and its summary.

## Private functions

- `__promotion__describe`
- `__promotion__load_project_ladders`

