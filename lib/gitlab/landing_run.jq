# The landing run among a merge request's pipelines: the newest merge-request
# pipeline created while the merge request carried the landing mark.
#
# A pipeline created while the mark was on is a landing run whoever created it
# (ADR.2@scheduler), because GitLab snapshots a merge request's labels when a
# pipeline is created and the rules read them there. So the mark's own history
# says which pipeline is the run, and one created before the mark went on, or
# after it came off, ran the governance checks alone and is not this.
#
# Input:  {pipelines: [{id, sha, status, source, created_at}],
#          events: [{action, created_at, label: {name}}], label}
# Output: {id, sha, status} | null
#
#   {"pipelines":[{"id":7035,"sha":"24d3b90f","status":"running",
#                  "source":"merge_request_event","created_at":"2026-09-25T00:29:30Z"}],
#    "events":[{"action":"add","created_at":"2026-09-25T00:16:31Z",
#               "label":{"name":"scheduler/next-merge"}}],
#    "label":"scheduler/next-merge"}
#     ->  {"id":"7035","sha":"24d3b90f","status":"running"}

include "landing_status";

# The events about the mark, whatever else the merge request was labelled.
def marks($label): [ (.events // [])[] | select((.label.name // "") == $label) ];

# When the mark last went on, and null for a merge request that never carried it.
def marked_at($label):
  marks($label)
  | map(select(.action == "add") | .created_at)
  | max;

# When the mark came off after it last went on, and null while it is still on.
def unmarked_at($label; $from):
  marks($label)
  | map(select(.action == "remove" and .created_at > $from) | .created_at)
  | min;

# A merge-request pipeline created inside the window the mark was on for.
def in_window($from; $until):
  .source == "merge_request_event"
  and .created_at >= $from
  and ($until == null or .created_at < $until);

def newest_marked($from; $until):
  [ (.pipelines // [])[] | select(in_window($from; $until)) ]
  | sort_by(.created_at)
  | last;

. as $in
| marked_at($in.label) as $from
| if $from == null then null
  else
    newest_marked($from; unmarked_at($in.label; $from))
    | if . == null then null else as_run end
  end
