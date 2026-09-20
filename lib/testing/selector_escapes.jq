# selector_escapes.jq -- the failing tests each selector's own answer would
# have skipped: per selector on the record, over the file-keyed suite rows,
# the failed keys its tests for that suite leave out. A package-keyed row is
# not judged here, since a selector speaks in files.
#
#   input:    the run's metrics record
#   $failed:  per suite, the join keys the full-suite reports mark failed
#
#   {"areas": [], "trace": ["test/b.bats"]}

def file_keyed_suites:
  [ .suites[] | select((.escape_key // "file-path") == "file-path") | .suite ];

# One selector's escapes: every file-keyed suite's failures its tests for
# that suite do not include.
def selector_escapes($suites; $selector):
  [ $suites[] as $suite
    | ($failed[$suite] // []) - (($selector.tests // {})[$suite] // []) ]
  | flatten
  | unique;

# Every selector's escapes, keyed by id.
def escapes:
  file_keyed_suites as $suites
  | reduce (.selection.selectors // [])[] as $selector ({};
      .[$selector.id] = selector_escapes($suites; $selector));

escapes
