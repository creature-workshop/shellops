# findings.jq -- the findings behind a scorecard's gap counts, as markdown list
# lines: one per finding, in the report's order, nothing for a category that
# has none. Trace gaps are listed with the file that the most tests read
# first. Run with -r. Empty output means a clean mapping.
#
# Input: the scorecard (configured true).

include "testing";

# A value as inline code.
def code: "`\(.)`";

# The unmapped files by top-level directory as one line, or nothing.
def unmapped_line:
  (.top_level // {})
  | select(. != {})
  | "- unmapped files: " + (to_entries | map("\(.key | code) (\(.value))") | join(", "));

def missing_line:
  "- missing area path: \(.area | code): \(.path | code)";

def dead_line:
  "- dead test entry: \(.area | code)/\(.suite | code): \(.entry | code)";

# One suite's orphans ({key, value}) as a line.
def orphans_line:
  "- orphan tests (\(.key | code)): " + (.value | map(code) | join(", "));

# The untested areas as one line, or nothing.
def untested_line:
  select(. != [])
  | "- untested areas: " + (map(code) | join(", "));

# The area a directory would be declared as: its grouper's name, dotted with
# the directory's own.
def suggested_area:
  "\(.area).\(.path | basename)";

# An undeclared directory with the declaration that would claim it.
def undeclared_line:
  "- undeclared directory (advisory): \(.path | code) falls to \(.area | code); declare \(suggested_area | code) with source \(.path | code)";

# The trace gaps with the file that the most tests read first, and files
# that equally many tests read in the order of their paths.
def by_tests_reading: sort_by(-(.tests | length), .file);

# A trace gap: the file, the area it falls to, and how many tests read it
# that a change there would not select. The tests themselves stay in the
# report's JSON; a comment names the file to fix, not the suite.
def trace_gap_line:
  "- trace gap (advisory): \(.file | code) falls to \(.area | code); \(.tests | length) test(s) read it that a change there would not select";

# A suite seen reaching out of tree unmarked: the suite, how many of its
# tests reached out, and the declaration that would say so.
def reach_gap_line:
  "- reaching out of tree (advisory): suite \(.suite | code) is not marked \("out_of_tree" | code); \(.tests | length) test(s) reached an address or a program the trace cannot follow (\([.tests[] | .connects[], .execs[]] | unique | map(code) | join(", ")))";

# Every finding's line, category by category, as one stream.
def lines:
  (.unmapped // {} | unmapped_line),
  (.missing_paths[]? | missing_line),
  (.dead_tests[]? | dead_line),
  (.orphans // {} | to_entries[] | orphans_line),
  (.untested_areas // [] | untested_line),
  (.undeclared_dirs[]? | undeclared_line),
  (.trace_gaps // [] | by_tests_reading[] | trace_gap_line),
  (.reach_gaps[]? | reach_gap_line);

[ .gaps | lines ] | join("\n")
