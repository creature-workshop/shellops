# Orphan tests per suite: files under the suite root matching the suite
# patterns that no area's attached tests include, as {"<suite>": [<file>, ...]}.
# Suites with no root (an unregistered or layout-less runner) and suites with
# no orphans are absent.
#
# Input: the attached areas (every .tests filled in).
# Args:  --argjson suites {<suite>: {...}}    the effective suites
#        --argjson files  [<file>, ...]       the tracked tree, repo-relative
#
# The universe is what glob_files.jq would find under the root; the attached
# side resolves each entry the way dead_tests.jq judges liveness -- a glob to
# its component-wise matches, a literal to itself. A resolved match outside
# the universe subtracts nothing, so over-approximating there is harmless.

include "path";
include "discovery";
include "testmap";
include "structs";

# A suite pattern field as a list -- a string becomes one entry, anything
# absent none; the same normalization testing_suite_patterns applies in shell.
def patterns(f):
  f | if type == "array" then . elif type == "string" then [.] else [] end;

# The suite's file universe: discoverable tracked files under its root that
# its patterns keep.
def universe($files; $root; $suite):
  [ $files[] | select(discoverable) | select(covered_by([$root])) ]
  | matching(patterns($suite.glob); patterns($suite.exclude))
  | unique;

# The files the areas' attached entries for one suite resolve to.
def attached($areas; $files; $key):
  [ $areas[]
    | normalized_tests
    | (.[$key] // [])[]
    | if has_glob_chars
      then . as $entry | $files[] | select(matches_path_glob($entry))
      else .
      end
  ];

. as $areas
| reduce ($suites | to_entries[]) as $s ({};
    ($s.value.root // "") as $root
    | if $root == "" then .
      else
        ( universe($files; $root; $s.value)
          | difference(attached($areas; $files; $s.key))
        ) as $orphans
        | if $orphans == [] then . else . + { ($s.key): $orphans } end
      end)
