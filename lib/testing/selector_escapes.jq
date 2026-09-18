# selector_escapes.jq -- the failing tests each selector's own answer would
# have skipped: per selector on the record, over the file-keyed suite rows,
# the failed keys its tests for that suite leave out. How a shadow selector
# is judged before it may leave a test out, and how an escape is laid at a
# tier's door. A package-keyed row is not judged here: a selector speaks in
# files, and the join for packages is the run's own.
#
# Input: the run's metrics record. $failed: per suite, the join keys the
# pipeline's full-suite reports mark failed, read under that suite's
# escape_key ({<suite>: [<key>, ...]}).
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

file_keyed_suites as $suites
| reduce (.selection.selectors // [])[] as $selector ({};
    .[$selector.id] = selector_escapes($suites; $selector))
