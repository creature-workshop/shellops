# GitLab's own word for how a run stands, as one of the four the landing
# queue's tick knows (lib/scheduler/api.sh).
#
# Every word for a run that has started and not finished reads as running, and
# a run that never ran is one the tick starts again. A run waiting on a person
# is neither, so it is named rather than guessed at, and so is a word this
# GitLab has that the adaptor has not met.
#
#   "pending" | landing_status  ->  "running"

def landing_status:
  if IN("created", "waiting_for_resource", "preparing", "pending", "running", "scheduled") then "running"
  elif . == "success" then "success"
  elif . == "failed" then "failed"
  elif IN("canceled", "canceling", "skipped") then "canceled"
  else error("a run status the adaptor does not know: \(.)")
  end;

def as_run:
  { id: (.id | tostring), sha: .sha, status: (.status | landing_status) };
