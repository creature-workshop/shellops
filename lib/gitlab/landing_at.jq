# The merge request whose merge landed a commit, among the merge requests
# the commit is part of: the one whose merge commit it is. Null when it is
# none's, a commit that reached the branch some other way.
#
# Input:  {reviews: [{iid, merge_commit_sha, ...}], sha}
# Output: iid | null
#
#   {"reviews": [{"iid": 12, "merge_commit_sha": "7d68"}], "sha": "7d68"}  ->  12

. as $in
| [ ($in.reviews // [])[] | select(.merge_commit_sha == $in.sha) ]
| if length == 0 then null else .[0].iid end
