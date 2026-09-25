# select.jq -- what the trace map selects for a diff against its commit: the
# tests whose reads meet a changed or deleted path or whose probes meet an
# added one, and the test files the diff itself touches; and which of the
# review's changed files the map can speak for, and which tests it speaks
# for at all: the ones it holds an entry for. A path the map has no record
# of is left unclaimed for the next tier; a test the map has no entry for is
# unknown to it, so a prior's word on that test stands; and a suite marked
# out_of_tree is left to the static tier: its recorded reads are incomplete
# by nature.
#
#   input:     the trace map (schema/testing-trace.schema.json)
#   $diff:     the diff against the map's commit, as "<status>TAB<path>" lines
#   $changed:  the review's changed files, the ones a claim is about
#   $suites:   the effective suites, whose root and glob say what a new test
#              file looks like
#
#   {tests: {unit: ["test/a.bats"]}, claimed: ["lib/a.sh"], unclaimed: ["docs/x.md"],
#    known: {unit: ["test/a.bats", "test/b.bats"]}}

include "testing";

def parsed_diff:
  [ $diff[] | split("\t") | select(length == 2) | { status: .[0], path: .[1] } ];

def paths_with(f):
  [ parsed_diff[] | select(f) | .path ];

# The paths a test's recorded reads must meet: every file the diff changed
# or removed. An added file was not there to read.
def touched:
  paths_with(.status != "A");

def added:
  paths_with(.status == "A");

def diff_paths:
  [ parsed_diff[] | .path ];

# A suite pattern field as a list, the same normalization the resolver makes.
def patterns(f):
  f | if type == "array" then . elif type == "string" then [.] else [] end;

# The suites the trace may speak for: every one but an out-of-tree suite.
def in_tree($suite):
  ($suites[$suite].reach // "in_tree") != "out_of_tree";

# The map with the out-of-tree suites left out.
def traceable_map:
  .suites |= with_entries(select(.key | in_tree(.)));

# The suites a path is a test file of by their root and patterns. The
# suite's fields are bound before the path is tested against them, since a
# filter argument reads its input where it is used.
def suites_of_test_path($path):
  [ $suites | to_entries[]
    | select(.key | in_tree(.))
    | (.value.root // "") as $root
    | select($root != "")
    | patterns(.value.glob) as $globs
    | patterns(.value.exclude) as $excludes
    | select($path | covered_by([$root]))
    | select([$path] | matching($globs; $excludes) | length > 0)
    | .key ];

# Whether a test's observation meets the diff: a read of a touched path, or a
# probe for an added one.
def meets($touched; $added):
  any(.reads[]; . as $r | $touched | index($r) != null)
  or any(.probes[]; . as $p | $added | index($p) != null);

# The tests the map selects, per suite, for their reads and probes.
def selected_by_map($touched; $added):
  [ .suites | to_entries[]
    | .key as $suite
    | .value.tests | to_entries[]
    | select(.value | meets($touched; $added))
    | { suite: $suite, test: .key } ];

# The test files the diff itself touches: a key of the map, or a new file a
# suite's root and patterns recognise.
def selected_as_tests:
  . as $map
  | [ diff_paths[] as $path
      | ( [ $map.suites | to_entries[] | select(.value.tests | has($path)) | .key ]
          + suites_of_test_path($path) | unique )[]
      | { suite: ., test: $path } ];

# Every path the map holds a fact about.
def known_paths:
  [ .suites[].tests[] | .reads[], .probes[] ] | unique;

def tests_by_suite($pairs):
  reduce $pairs[] as $pair ({}; .[$pair.suite] += [$pair.test])
  | map_values(unique);

# Whether the map can speak for a changed file: it holds a fact about it, or
# the file is a test file, known or new.
def claimed_by($map; $known):
  . as $file
  | ($known | index($file) != null)
    or ($map.suites | any(.[]; .tests | has($file)))
    or (suites_of_test_path($file) | length > 0);

# The tests the map holds an entry for, per suite: what the map speaks for,
# so a settled run leaves out only those and never a test the map has not
# seen.
def known_tests:
  .suites | map_values(.tests | keys);

# What the map selects and claims for the diff, and the tests it speaks for.
def selection:
  traceable_map
  | . as $map
  | touched as $touched
  | added as $added
  | known_paths as $known
  | (selected_by_map($touched; $added) + selected_as_tests) as $pairs
  | [ $changed[] | select(claimed_by($map; $known)) ] as $claimed
  | { tests: tests_by_suite($pairs),
      claimed: $claimed,
      unclaimed: ($changed - $claimed),
      known: ($map | known_tests) };

selection
