# plan.jq -- the plan a traced run starts from: the map's suites, each
# traceable suite's runner with no entries yet, and the files to trace, every
# file of every traceable suite in sorted order, suite by suite.
#
#   input:  the traceable suites, {<name>: {runner, files}}
#
#   {suites: {unit: {runner: "bats", tests: {}}},
#    work: [{suite: "unit", file: "test/a.bats"}, {suite: "unit", file: "test/b.bats"}]}

# The map's suites: each traceable suite's runner, with no entries yet.
def suites:
  map_values({ runner, tests: {} });

# Every file of every traceable suite, in sorted order.
def work:
  [ (to_entries | sort_by(.key))[]
    | .key as $suite
    | (.value.files | sort)[]
    | { suite: $suite, file: . } ];

def plan:
  { suites: suites, work: work };

plan
