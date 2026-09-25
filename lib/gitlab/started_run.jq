# The run GitLab answers a landing run's creation with, in the shape the tick
# reads a run in.
#
# Input:  the pipeline, {id, sha, status}
# Output: {id, sha, status}, the status as the tick's own word for it
#
#   {"id":7035,"sha":"24d3b90f","status":"created"}
#     ->  {"id":"7035","sha":"24d3b90f","status":"running"}

include "landing_status";

as_run
