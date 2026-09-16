# Reshape a GitLab GraphQL mergeRequest node into a flatter object that
# parallels the Forgejo REST pull-request shape (so callers like
# pr-hygiene can stay forge-agnostic).
#
# Input: {iid, title, description, labels: {nodes: [{title,...}]},
#         assignees: {nodes: [{username,...}]}, ...}
# Output: {iid, number, title, body, state, sha, labels: [{name,...}],
#          assignees: [{login,...}], ...}

. as $mr |
{
  iid: $mr.iid,
  number: ($mr.iid | tonumber? // $mr.iid),
  title: $mr.title,
  body: ($mr.description // ""),
  state: $mr.state,
  sha: $mr.diffHeadSha,
  draft: ($mr.draft // false),
  head: $mr.sourceBranch,
  base: $mr.targetBranch,
  html_url: $mr.webUrl,
  labels: [
    ($mr.labels.nodes // [])[]
    | { name: .title, color: .color, description: .description }
  ],
  assignees: [
    ($mr.assignees.nodes // [])[]
    | { login: .username, name: .name }
  ],
  user: (
    if $mr.author == null then null
    else { login: $mr.author.username, name: $mr.author.name }
    end
  )
}
