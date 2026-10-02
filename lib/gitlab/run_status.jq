# The run state of a commit GitLab holds, read off its latest pipeline.
#
# Input: a commit as the commits endpoint returns it, with .last_pipeline
#        null when no pipeline ever ran on it.
# Output: {carried: true, state: "none"|"pending"|"success"|"failure", url}

include "run_state";

def url:
  .web_url // "";

.last_pipeline | {carried: true, state: run_state, url: url}
