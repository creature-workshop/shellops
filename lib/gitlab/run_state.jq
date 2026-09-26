# GitLab's own word for how a pipeline stands, as the run state the forge
# contract reports: none for no pipeline, and for the one GitLab keeps of
# running nothing; failure for a run that did not pass, failed or canceled;
# success; and pending for everything still to finish, created, running or
# waiting on a person.
#
#   {"status": "canceled"} | run_state  ->  "failure"
#   null | run_state                    ->  "none"

def run_state:
  if . == null then "none"
  elif .status == "success" then "success"
  elif .status == "skipped" then "none"
  elif (.status | IN("failed", "canceled")) then "failure"
  else "pending"
  end;
