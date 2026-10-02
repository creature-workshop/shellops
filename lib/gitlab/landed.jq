# A landed merge request as check C reads it (lib/releases/_tested.sh): the
# head that was merged, GitLab's own ref for that head, and the run on the
# head as GitLab holds it.
#
# Input:  a merge request as the merge requests endpoint returns it
# Output: {iid, head, head_ref, run: {sha, state}}
#
#   {"iid": 12, "sha": "b3d2", "head_pipeline": {"sha": "b3d2", "status": "success"}}
#     ->  {"iid": 12, "head": "b3d2", "head_ref": "refs/merge-requests/12/head",
#          "run": {"sha": "b3d2", "state": "success"}}

include "run_state";

{
  iid: .iid,
  head: .sha,
  head_ref: "refs/merge-requests/\(.iid)/head",
  run: {sha: (.head_pipeline.sha // ""), state: (.head_pipeline | run_state)}
}
