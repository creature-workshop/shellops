# areas__compute_areas -- the canonical flat area set from a manifest testing config,
# resolved in a single jq pass.
#
# Expands any string-shorthand child ("name": "path") to its full node
# {source: "path"}, flattens testing.areas to a flat map keyed by dotted area name
# (via the structs `flatten` primitive), then resolves inheritance from the dotted
# ancestry:
#   full_suite  the nearest ancestor (incl. self) that sets it, else false.
#   inert       true when the nearest ancestor (incl. self) that declares a
#               tests block declares it empty: the area is no-code by
#               declaration, so selecting nothing for it is right.
#   coverage    testing.coverage overlaid per-field by each ancestor's own
#               coverage, root -> self (nearer wins); omitted when empty.
# Each emitted area carries paths (a one-element source list, or [] for a virtual
# area), tests (suite-keyed globs), full_suite, and coverage (only when gated).
#
# Input: the testing config object (.areas tree, optional .coverage default gate).

include "array";
include "flatten";

# An areas map with each string-shorthand entry ("name": "path") expanded to its
# full node {source: "path"}, recursively through nested areas, so the flatten and
# inheritance pass downstream sees only object nodes.
def normalize_areas:
  with_entries(
    .value |= (
      if type == "string" then { source: . }
      else (if has("areas") then .areas |= normalize_areas else . end)
      end
    )
  );

# The ancestor keys of a dotted area name, root -> self:
# "engine.parser" -> ["engine", "engine.parser"].
def ancestry_chain:
  split(".") as $parts
  | [range(1; ($parts | length) + 1) | $parts[:.] | join(".")];

# full_suite resolved by inheritance: the value set by the nearest ancestor (self
# included) along $chain, or false when no ancestor in $flat sets it.
def inherited_full_suite($flat; $chain):
  ([$chain[] | $flat[.] | select(has("full_suite")) | .full_suite] | last) as $own
  | if $own == null then false else $own end;

# inert resolved by inheritance: true when the nearest ancestor (self included)
# along $chain that declares a tests block declares it empty. An area under no
# such declaration is not inert: it may be untested, which is a gap, not a
# choice.
def inherited_inert($flat; $chain):
  ([$chain[] | $flat[.] | select(has("tests")) | .tests] | last) as $declared
  | $declared == {};

# coverage resolved by inheritance: the root default overlaid per-field by each
# ancestor's own coverage from root down to self, so nearer ancestors win.
def inherited_coverage($flat; $chain; $rootcov):
  reduce $chain[] as $a ($rootcov; . + ($flat[$a].coverage // {}));

# A source path as an area's one-element paths list, or [] for a virtual area.
def paths_for($source):
  if $source == "" then [] else [$source] end;

# An effective coverage gate as a {coverage: ...} fragment, or {} when ungated.
def coverage_field($cov):
  if ($cov | length) > 0 then { coverage: $cov } else {} end;

# One flattened area's resolved entry: paths, tests, inherited full_suite, and
# coverage (present only when an effective gate exists).
def area_entry($flat; $key; $chain; $rootcov):
  { paths: paths_for($flat[$key].source // ""),
    tests: ($flat[$key].tests // {}),
    inert: inherited_inert($flat; $chain),
    full_suite: inherited_full_suite($flat; $chain) }
  + coverage_field(inherited_coverage($flat; $chain; $rootcov));

. as $cfg
| ($cfg.coverage // {}) as $rootcov
| ($cfg.areas // {} | normalize_areas | flatten("areas"; ".")) as $flat
| reduce ($flat | keys_unsorted[]) as $key ({};
    . + { ($key): area_entry($flat; $key; ($key | ancestry_chain); $rootcov) }
  )
