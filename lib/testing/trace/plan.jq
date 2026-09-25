# plan.jq -- the plan a traced run starts from: the prior map's entries
# carried forward where they still hold, and the files left to trace, in
# sorted order. An entry holds when its suite is still traced by the same
# runner, its file is still one of the suite's, it names the commit it was
# traced at, and none of the files it names, the test file among them,
# differ between that commit and this run's. A suite the prior never traced,
# a file it has no entry for, an entry naming no commit, and an entry whose
# commit the diffs leave out are traced.
#
#   input:    the prior map (schema/testing-trace.schema.json), or null
#   $suites:  the traceable suites, {<name>: {runner, files}}
#   $diffs:   per commit a prior entry was traced at, the files differing
#             between it and this run's commit: {<commit>: [paths]}
#
#   {suites: {unit: {runner: "bats", tests: {"test/a.bats": {...}}}},
#    work: [{suite: "unit", file: "test/b.bats"}], carried: 1}

# The diffs as one lookup per commit: {<commit>: {<path>: true}}.
def differing:
  $diffs | map_values(map({ (.): true }) | add // {});

# The prior's entry for a file of a suite, or null: none when the prior
# never traced the suite, or traced it through another runner.
def prior_entry($suite; $file):
  .suites[$suite] as $traced
  | if $traced == null or $traced.runner != $suites[$suite].runner then null
    else $traced.tests[$file] end;

# Whether a prior entry still holds for its file, given the lookup.
def holds($file; $differing):
  . as $entry
  | $entry != null
    and ($entry.commit | type) == "string"
    and ($differing | has($entry.commit))
    and all((($entry.reads // []) + ($entry.probes // []) + [$file])[];
            $differing[$entry.commit][.] != true);

# Every file of every traceable suite, in sorted order, with the prior's
# entry for it and whether that entry carries.
def items($differing):
  . as $prior
  | [ ($suites | to_entries | sort_by(.key))[]
      | .key as $suite
      | (.value.files | sort)[] as $file
      | { suite: $suite, file: $file, entry: ($prior | prior_entry($suite; $file)) }
      | .carried = (.entry | holds($file; $differing)) ];

# The map's suites: each traceable suite's runner, and the entries carried.
def carried_suites($items):
  [ ($suites | to_entries | sort_by(.key))[]
    | .key as $suite
    | { key: $suite,
        value: { runner: .value.runner,
                 tests: ([ $items[] | select(.suite == $suite and .carried)
                           | { key: .file, value: .entry } ] | from_entries) } } ]
  | from_entries;

def plan:
  differing as $differing
  | items($differing) as $items
  | { suites: carried_suites($items),
      work: [ $items[] | select(.carried | not) | { suite, file } ],
      carried: ([ $items[] | select(.carried) ] | length) };

plan
