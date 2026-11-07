# Normalizes a coverage.py JSON report into the coverage report shape
# (lib/coverage/jq/coverage.jq). coverage.py counts statements, so the metric
# is "lines".
#
#   input:    coverage.json -- {files: {<path>: {summary: {covered_lines,
#             num_statements, ...}}}, totals: {covered_lines, num_statements, ...}}
#   $prefix:  the suite's project_dir, "." at the root; file paths, which
#             coverage.py spells relative to where it ran, are put under it
#   $suite:   the suite name the run belongs to, recorded on every file entry

include "coverage";

# A file's path relative to the workspace root: the project dir joined in
# front of it, unless the project dir is the root.
def rooted($path):
  if $prefix == "." or $prefix == "" then $path else $prefix + "/" + $path end;

# The files entries: one per measured file, keyed by workspace-relative path.
def files:
  [ .files | to_entries[]
    | { key: rooted(.key),
        value: file_entry(.value.summary.covered_lines; .value.summary.num_statements; $suite; "python") } ];

report("lines"; files; .totals.covered_lines; .totals.num_statements)
