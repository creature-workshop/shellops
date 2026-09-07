# Normalizes a cargo-llvm-cov JSON export into the coverage report shape
# (lib/coverage/jq/coverage.jq). The export's region counts are used, so the
# metric is "regions".
#
#   input:   llvm-cov.json -- {data: [{files: [{filename, summary: {regions:
#            {count, covered, ...}, ...}}], totals: {regions: {...}, ...}}]}
#   $root:   the absolute workspace root; file paths are made relative to it
#   $suite:  the suite name the run belongs to, recorded on every file entry

include "coverage";

# The files entries: one per exported file, keyed by workspace-relative path.
def files($export):
  [ $export.files[]
    | { key: relative($root; .filename),
        value: file_entry(.summary.regions.covered; .summary.regions.count; $suite; "llvm_cov") } ];

.data[0] as $export
| report("regions"; files($export); $export.totals.regions.covered; $export.totals.regions.count)
