# escapes.jq -- the failing tests a narrowed selection would have skipped.
#
# Input: the run's metrics record. $failed: the test files the pipeline's
# full-suite reports mark failed, spelled the way the record's suite rows
# spell them (repo-relative). A record that did not narrow has no escapes:
# selection either ran everything or chose nothing to leave out.

. as $record
| if $record.selection.mode != "selected" then []
  else
    ([$record.suites[].tests // []] | flatten) as $selected
    | ($failed - $selected) | sort
  end
