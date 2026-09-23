# lib/gitlab/project.sh (fragment)

Which GitLab project a call addresses: the subgroup-aware project path and the encoded id REST wants, resolved from the options, CI, the origin remote or the manifest.

## Private functions

- `__gitlab__project_path`
- `__gitlab__is_manifest_identity`
- `__gitlab__project_path_from_remote`
- `__gitlab__project_id`

