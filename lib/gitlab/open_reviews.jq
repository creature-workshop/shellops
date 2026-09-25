# The open merge requests as the merge-requests endpoint lists them, each as
# the landing queue's tick reads one: its iid, its head, the branch it
# targets and the labels it carries.
#
# Input:  [{iid, sha, target_branch, labels: [name], ...}, ...]
# Output: [{iid, head, target, labels}, ...]
#
#   [{"iid":555,"sha":"b3d27cf9","target_branch":"main","labels":["type/feature"],"squash":false}]
#     ->  [{"iid":555,"head":"b3d27cf9","target":"main","labels":["type/feature"]}]

[ .[] | { iid: .iid, head: .sha, target: .target_branch, labels: (.labels // []) } ]
