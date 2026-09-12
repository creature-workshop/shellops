# escapes.jq -- the failing tests a narrowed selection would have skipped:
# per suite row, the failed keys the row's run left out, deduplicated across
# suites. A record that did not narrow has none: selection either ran
# everything or chose nothing to leave out.
#
# Input: the run's metrics record. $failed: per suite, the join keys the
# pipeline's full-suite reports mark failed, read under that suite's
# escape_key ({<suite>: [<key>, ...]}).

# Whether selection narrowed the run at all.
def narrowed:
  .selection.mode == "selected";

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

if narrowed then escapes
else []
end
