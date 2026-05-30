# Reshape a Forgejo REST pull-request response into the canonical
# pull-request shape (see lib/forge/schema/pull-request.json).
#
# Input: Forgejo GET /repos/:owner/:repo/pulls/:number response

. as $pr |
{
  number: $pr.number,
  title: $pr.title,
  body: ($pr.body // ""),
  state: $pr.state,
  draft: ($pr.draft // false),
  head: $pr.head.ref,
  base: $pr.base.ref,
  url: $pr.html_url,
  labels: [
    ($pr.labels // [])[]
    | { name: .name, color: .color, description: .description }
  ],
  assignees: [
    ($pr.assignees // [])[]
    | { username: .login, name: (.full_name // .login) }
  ],
  author: (
    if $pr.user == null then null
    else { username: $pr.user.login, name: ($pr.user.full_name // $pr.user.login) }
    end
  )
}
