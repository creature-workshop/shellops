# The facts reads.awk printed, as the observation a test's trace leaves: the
# tracked files it read and probed for, the programs it started and the
# internet addresses it reached for, each sorted and unique.
#
# Input: the fact lines, an array of "<kind>TAB<value>" strings.

def values_of($kind):
  [ .[] | split("\t") | select(.[0] == $kind) | .[1] ] | unique;

def observation:
  { reads: values_of("read"),
    probes: values_of("probe"),
    execs: values_of("exec"),
    connects: values_of("connect") };

observation
