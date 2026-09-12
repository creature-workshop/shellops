# The run state of a commit GitHub holds, read off its check runs.
#
# Input: the check-runs page for the commit, {total_count, check_runs:
#        [{status, conclusion, html_url, ...}]}, where status is queued,
#        in_progress or completed and conclusion is set once completed.
# Output: {carried: true, state: "none"|"pending"|"success"|"failure", url}

# A skipped check ran nothing and is left out.
def runs:
  [.check_runs[] | select(.conclusion != "skipped")];

# Neutral counts as passed, as GitHub itself treats it.
def failed:
  map(select(
    .status == "completed"
    and (.conclusion | IN("failure", "cancelled", "timed_out", "action_required", "stale", "startup_failure"))
  ));

def open:
  map(select(.status != "completed"));

# One failed check settles the answer whatever the others are still doing.
def state:
  if length == 0 then "none"
  elif (failed | length) > 0 then "failure"
  elif (open | length) > 0 then "pending"
  else "success"
  end;

def url:
  (failed[0] // .[0] // {}).html_url // "";

runs | {carried: true, state: state, url: url}
