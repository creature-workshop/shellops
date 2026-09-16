# Reshape GitLab's REST pipeline list into the runs the forge contract
# answers with: each as its id, a string.
#
# Input:  [{id: 4248, sha, ref, status, created_at, ...}, ...]
# Output: [{id: "4248"}, ...]

[ .[] | { id: (.id | tostring) } ]
