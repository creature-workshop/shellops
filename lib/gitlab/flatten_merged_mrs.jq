# Why the client-side mergedAt filter: GitLab's `updatedAfter` filters on
# updated_at, not merged_at, so the server over-includes merge requests touched
# after $since but merged before it. Re-filter on mergedAt so only those merged
# at or after $since survive. An empty $since keeps every node (any string >= ""
# is true).

[
  .[]
  | select(.mergedAt >= $since)
  | {
      iid: .iid,
      merged_at: .mergedAt,
      labels: [(.labels.nodes // [])[].title]
    }
]
