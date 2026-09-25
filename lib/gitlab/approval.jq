# Whether a merge request's approval rules are met, and since when.
#
# The rules' own verdict is what GitLab answers with, so nobody here counts
# approvals or reads a name (ADR.6@global). The moment the merge request
# became ready is the earliest approval standing on it: a later approval adds
# nothing to a merge request the rules already cleared, and the queue orders
# by how long an entry has been waiting (ADR.19@global).
#
# Input:  the approvals payload, {approved, approved_by: [{approved_at}]}
# Output: {approved, approved_at}, the timestamp empty when nobody has approved
#
#   {"approved":true,"approved_by":[{"approved_at":"2026-09-24T23:36:37.454Z"}]}
#     ->  {"approved":true,"approved_at":"2026-09-24T23:36:37.454Z"}

def ready_at:
  [ (.approved_by // [])[] | .approved_at | select(. != null) ]
  | min
  // "";

{ approved: (.approved // false), approved_at: ready_at }
