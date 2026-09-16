# escapes.jq -- the failing tests a selection would have skipped: per suite
# row, the failed keys the row's run left out, deduplicated across suites. A
# record that ran everything has none, since nothing was left out. A record
# that ran nothing left everything out, and its rows say so with selected 0,
# so every failure its suites had is one.
#
# Input: the run's metrics record. $failed: per suite, the join keys the
# pipeline's full-suite reports mark failed, read under that suite's
# escape_key ({<suite>: [<key>, ...]}).

# Whether selection ran the whole suite, leaving nothing out.
def widened:
  .selection.mode == "full_suite";

# The keys a row's selection ran, in the spelling its escape_key joins on: the
# selected packages under package, the selected files otherwise. Null when the
# row ran its whole suite.
def selected_keys:
  if (.escape_key // "file-path") == "package" then .packages
  else .tests
  end;

# One row's escapes among its suite's failures: every failure when the suite
# ran nothing, none when it ran everything, otherwise the failures its
# selection left out.
def row_escapes($failures):
  if .selected == 0 then $failures
  elif selected_keys == null then []
  else $failures - selected_keys
  end;

# Every row's escapes, as one sorted list.
def escapes:
  [ .suites[] | row_escapes($failed[.suite] // []) ]
  | flatten
  | unique;

if widened then []
else escapes
end
