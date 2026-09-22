# Normalize GitLab REST label responses (or a list of them) into the same
# shape Forgejo returns so labels__diff_labels in labels/api.sh works unchanged.
#
# GitLab returns {id, name, color, description, is_project_label, ...}
# with color as "#rrggbb" (hash-prefixed). Forgejo returns the same minus
# the hash. Strip the hash so labels__diff_labels normalize_color picks up matches.

[
  .[]
  | {
      id: .id,
      name: .name,
      color: (.color | sub("^#"; "")),
      description: (.description // ""),
      is_archived: false
    }
]
