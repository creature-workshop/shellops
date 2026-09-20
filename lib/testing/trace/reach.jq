# reach.jq -- the suites whose tests were seen reaching outside their
# process tree without saying so: a test that connected to an address other
# than loopback, or started a program that reaches another host or a
# container, in a suite the config does not mark out_of_tree.
#
#   input:    the trace map (schema/testing-trace.schema.json)
#   $suites:  the effective suites ({<suite>: {reach, ...}})
#
#   [{"suite": "unit", "tests": [{"test": "test/a.bats",
#     "connects": ["93.184.216.34"], "execs": ["curl"]}]}]

# The programs whose start says the test reaches another host or a
# container, wherever the trace cannot follow.
def reaching_programs:
  ["curl", "docker", "kubectl", "podman", "ssh"];

# Whether an address is loopback: IPv4 127.0.0.0/8 or IPv6 ::1.
def loopback:
  startswith("127.") or . == "::1";

def outside_connects:
  [ .connects[] | select(loopback | not) ];

def reaching_execs:
  [ .execs[] | select(. as $p | reaching_programs | index($p) != null) ];

# One test's reach, or nothing when it stayed inside its tree.
def reach_of($test):
  outside_connects as $connects
  | reaching_execs as $execs
  | select(($connects + $execs) != [])
  | { test: $test, connects: $connects, execs: $execs };

def undeclared($suite):
  ($suites[$suite].reach // "in_tree") != "out_of_tree";

# One suite's reaching tests, or nothing when none reached out.
def suite_reach:
  .key as $suite
  | [ .value.tests | to_entries[] | .key as $test | .value | reach_of($test) ] as $tests
  | select($tests != [])
  | { suite: $suite, tests: ($tests | sort_by(.test)) };

# The suites seen reaching out unmarked, sorted.
def reach_gaps:
  [ .suites | to_entries[] | select(.key | undeclared(.)) | suite_reach ]
  | sort_by(.suite);

reach_gaps
