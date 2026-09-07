# coverage.jq -- the coverage report shape in jq, shared by every coverage
# runner's report.jq so two runners cannot spell the shape differently.
# lib/coverage/api.sh documents the shape and gates on it.
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be). A
# consumer reaches these by passing this directory to jq as -L and writing
# `include "coverage";` in its own filter.

# A file path made relative to the workspace root.
def relative($root; $path):
  $path | ltrimstr($root + "/");

# One file's entry: what was covered out of what could be, attributed to the
# suite and runner that measured it.
def file_entry($covered; $total; $suite; $runner):
  { covered: $covered, total: $total, suite: $suite, runner: $runner };

# The report: the metric the counts count, the files object built from
# [{key: <path>, value: <file_entry>}] entries, and the workspace totals.
def report($metric; $entries; $covered; $total):
  { metric: $metric,
    files: ($entries | from_entries),
    totals: { covered: $covered, total: $total } };
