# The run state of a commit Forgejo holds, read off its Actions runs.
#
# Input: the runs list filtered to the commit, {total_count, workflow_runs:
#        [{status, html_url, ...}]}, where status is one of unknown, waiting,
#        running, blocked, success, failure, cancelled, skipped.
# Output: {carried: true, state: "none"|"pending"|"success"|"failure", url}

# A skipped run ran nothing and is left out.
def runs:
  [.workflow_runs[] | select(.status != "skipped")];

def failed:
  map(select(.status | IN("failure", "cancelled")));

def open:
  map(select(.status | IN("success", "failure", "cancelled") | not));

# One failed or cancelled run settles the answer whatever the others are still
# doing, so a gate reading it does not wait on runs whose outcome no longer
# matters.
def state:
  if length == 0 then "none"
  elif (failed | length) > 0 then "failure"
  elif (open | length) > 0 then "pending"
  else "success"
  end;

def url:
  (failed[0] // .[0] // {}).html_url // "";

runs | {carried: true, state: state, url: url}
