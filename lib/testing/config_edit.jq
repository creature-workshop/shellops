# config_edit.jq -- what kind of edit a testing config took between a review's
# base and head: additive when it only adds areas, tests, or suites, or drops
# tests from an area; remapping when it changes what an existing area or suite
# selects. A remapping also says how far it reaches: the head areas whose
# selection it changed, when every remapping is an area's and every removed
# area's path has an area at head, or the whole suite otherwise.
#
# Input: {base: {config, areas}, head: {config, areas}} -- each side's config
#        (from areas__load_areas_config) with its flat area map (from areas__compute_areas).
#
# An edit that only adds cannot change what an existing area selects, so the
# review's labels still say which tests to run and the added areas' tests join
# them. A test dropped from an area runs nowhere, so it widens nothing either.
# A remapped area is selected as if the review had touched it, so its tests
# and its importers' run, and a removed area's paths are selected through the
# head areas that claim them. A changed suite or setting may reroute any file,
# and so may a removed area's path that no area claims, so only the full suite
# covers those. Every remapping is named, so a widened run says which edit
# widened it.
#
#   {kind: "additive", added_areas: ["lib.beta"], remapped: [], scope: "none", widen_to: []}
#   {kind: "remapping", added_areas: [], remapped: ["area lib.alpha remapped"], scope: "areas", widen_to: ["lib.alpha"]}
#   {kind: "remapping", added_areas: [], remapped: ["suite unit changed"], scope: "full", widen_to: []}

include "testing";

# The part of a flat area selection reads: where it lives and whether it widens.
def mapping:
  {paths, full_suite};

# True when an area at head no longer selects what it did at base: its paths or
# full_suite tag changed, or it turned inert.
def area_remapped($base; $head):
  ($base | mapping) != ($head | mapping)
  or (($base.inert | not) and $head.inert);

def removed_area_names($base; $head):
  [ $base | keys[] | select($head[.] == null) ];

def remapped_area_names($base; $head):
  [ $base | keys[]
    | select($head[.] != null)
    | select(area_remapped($base[.]; $head[.])) ];

def removed_areas($base; $head):
  [ removed_area_names($base; $head)[] | "area \(.) removed" ];

def remapped_areas($base; $head):
  [ remapped_area_names($base; $head)[] | "area \(.) remapped" ];

def added_areas($base; $head):
  [ $head | keys[] | select($base[.] == null) ];

# A suite at base that is gone or different at head; a new suite is additive.
def suite_changes($base; $head):
  [ $base | keys[] | select($head[.] != $base[.]) | "suite \(.) changed" ];

# Everything in the config that is neither the tree nor the suites, apart from
# the coverage gate, which selection never reads.
def settings:
  del(.areas, .suites, .coverage);

def settings_changes($base; $head):
  if ($base | settings) == ($head | settings) then []
  else [ "settings changed" ]
  end;

# The head area each of a removed area's paths falls under, by the longest
# matching path, or null for a path no head area claims.
def claimants($base; $head):
  [ removed_area_names($base; $head)[] as $name
    | ($base[$name].paths // [])[] as $path
    | (source_area($head; $path) | .[0]) ];

def remapped:
  removed_areas(.base.areas; .head.areas)
  + remapped_areas(.base.areas; .head.areas)
  + suite_changes(.base.config.suites // {}; .head.config.suites // {})
  + settings_changes(.base.config; .head.config);

# The kind a list of remappings makes: none is additive, any is remapping.
def kind:
  if . == [] then "additive"
  else "remapping"
  end;

# True when the edit changed a suite or a setting, which may reroute any file.
def reroutes:
  (suite_changes(.base.config.suites // {}; .head.config.suites // {})
   + settings_changes(.base.config; .head.config)) != [];

# Where a remapping reaches: nowhere for an additive edit, the whole suite
# when a suite or a setting changed or a removed area's path has no claimant,
# and the named head areas otherwise.
def reach($remapped):
  if ($remapped | kind) == "additive" then {scope: "none", widen_to: []}
  elif reroutes or (claimants(.base.areas; .head.areas) | any(.[]; . == null))
  then {scope: "full", widen_to: []}
  else {scope: "areas",
        widen_to: ((remapped_area_names(.base.areas; .head.areas)
                    + claimants(.base.areas; .head.areas)) | unique)}
  end;

def classified($remapped):
  { kind: ($remapped | kind),
    added_areas: added_areas(.base.areas; .head.areas),
    remapped: $remapped }
  + reach($remapped);

classified(remapped)
