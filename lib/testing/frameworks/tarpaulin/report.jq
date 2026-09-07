# Normalizes a cargo-tarpaulin JSON report into the coverage report shape
# (lib/coverage/jq/coverage.jq). Tarpaulin counts lines, so the metric is
# "lines".
#
#   input:   tarpaulin-report.json -- {files: [{path: [components], covered,
#            coverable, ...}], covered, coverable, ...}
#   $root:   the absolute workspace root; file paths are made relative to it
#   $suite:  the suite name the run belongs to, recorded on every file entry

include "coverage";

# A file's path as one string. Tarpaulin splits an absolute path into
# components whose first is "/", so joining them naively doubles the slash.
def joined_path:
  if .[0] == "/" then "/" + (.[1:] | join("/")) else join("/") end;

# The files entries: one per reported file, keyed by workspace-relative path.
def files:
  [ .files[]
    | { key: relative($root; .path | joined_path),
        value: file_entry(.covered; .coverable; $suite; "tarpaulin") } ];

report("lines"; files; .covered; .coverable)
