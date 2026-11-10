# Orphan tests per suite: files under the suite root matching the suite
# patterns that no area's attached tests include, as {"<suite>": [<file>, ...]}.
# Suites with no root (an unregistered or layout-less runner) and suites with
# no orphans are absent.
#
# Input: two documents, a blank line between them: the attached areas (every .tests filled
#        in), then the tracked tree, repo-relative ([<file>, ...]).
# Args:  --argjson suites {<suite>: {...}}    the effective suites
#
# The universe is what glob_files.jq would find under the root; the attached
# side resolves each entry the way dead_tests.jq judges liveness -- a glob to
# its component-wise matches, a literal to itself. A resolved match outside
# the universe subtracts nothing, so over-approximating there is harmless.

include "array";
include "testing";

# A suite pattern field as a list -- a string becomes one entry, anything
# absent none; the same normalization testing__suite_patterns applies in shell.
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

input as $files
| . as $areas
| reduce ($suites | to_entries[]) as $s ({};
    ($s.value.root // "") as $root
    | if $root == "" then .
      else
        ( universe($files; $root; $s.value)
          | difference(attached($areas; $files; $s.key))
        ) as $orphans
        | if $orphans == [] then . else . + { ($s.key): $orphans } end
      end)
