# GitLab records a review state per reviewer, on that reviewer's interaction
# with the merge request rather than on the merge request itself, so a review
# with two reviewers can be waiting on one and settled with the other. Only the
# reviewers still holding REQUESTED_CHANGES survive here, and a merge request
# left with none of them drops out entirely -- the question is who is waiting,
# so a record with an empty reviewer list would answer it with a lie.

[
  .[]
  | {
      iid: .iid,
      url: .webUrl,
      branch: .sourceBranch,
      draft: .draft,
      reviewers: [
        (.reviewers.nodes // [])[]
        | select(.mergeRequestInteraction.reviewState == "REQUESTED_CHANGES")
        | .username
      ]
    }
  | select((.reviewers | length) > 0)
]
