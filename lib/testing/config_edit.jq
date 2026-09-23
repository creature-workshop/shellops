# config_edit.jq -- what kind of edit a testing config took between a review's
# base and head: additive when it only adds areas, tests, or suites, remapping
# when it changes what an existing area or suite selects.
#
# Input: {base: {config, areas}, head: {config, areas}} -- each side's config
#        (from areas__load_areas_config) with its flat area map (from areas__compute_areas).
#
# An edit that only adds cannot change what an existing area selects, so the
# review's labels still say which tests to run and the added areas' tests join
# them. Anything else may remap anything, and only the full suite covers that.
# Every remapping is named, so a widened run says which edit widened it.
#
#   {kind: "additive", added_areas: ["lib.beta"], remapped: []}
#   {kind: "remapping", added_areas: [], remapped: ["area lib.alpha remapped"]}

# The part of a flat area selection reads: where it lives and whether it widens.
def mapping:
  {paths, full_suite};

# True when a base area's tests are not all still on it at head: a suite's list
# lost an entry, or the suite itself is gone.
def tests_shrank($base; $head):
  any($base | to_entries[];
    .key as $suite
    | ($head[$suite] == null)
      or ((.value - ($head[$suite] // [])) != []));

# True when an area at head no longer selects what it did at base: its paths or
# full_suite tag changed, it turned inert, or it lost a test.
def area_remapped($base; $head):
  ($base | mapping) != ($head | mapping)
  or (($base.inert | not) and $head.inert)
  or tests_shrank($base.tests // {}; $head.tests // {});

def removed_areas($base; $head):
  [ $base | keys[] | select($head[.] == null) | "area \(.) removed" ];

def remapped_areas($base; $head):
  [ $base | keys[]
    | select($head[.] != null)
    | select(area_remapped($base[.]; $head[.]))
    | "area \(.) remapped" ];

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

def classified($remapped):
  { kind: ($remapped | kind),
    added_areas: added_areas(.base.areas; .head.areas),
    remapped: $remapped };

classified(remapped)
