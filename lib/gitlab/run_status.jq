# The run state of a commit GitLab holds, read off its latest pipeline.
#
# Input: a commit as the commits endpoint returns it, with .last_pipeline
#        null when no pipeline ever ran on it.
# Output: {carried: true, state: "none"|"pending"|"success"|"failure", url}

# A skipped pipeline is the record GitLab keeps of running nothing, so it is
# no run; failed and canceled are both a run that did not pass; everything
# else (created, pending, running, manual, ...) has not finished.
def state:
  if . == null then "none"
  elif .status == "success" then "success"
  elif .status == "skipped" then "none"
  elif (.status | IN("failed", "canceled")) then "failure"
  else "pending"
  end;

def url:
  .web_url // "";

.last_pipeline | {carried: true, state: state, url: url}
