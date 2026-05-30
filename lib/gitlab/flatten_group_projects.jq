# Reshape GitLab group.projects.nodes into the Forgejo org-repo shape
# (lib/forgejo/api.sh forgejo_list_org_repos returns
#  [{name, full_name, archived, html_url, ...}]).

[
  .[]
  | {
      name: .path,
      full_name: .fullPath,
      description: (.description // ""),
      archived: (.archived // false),
      html_url: .webUrl,
      ssh_url: .sshUrlToRepo,
      clone_url: .httpUrlToRepo
    }
]
