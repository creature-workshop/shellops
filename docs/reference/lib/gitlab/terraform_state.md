# lib/gitlab/terraform_state.sh (module)

The Terraform state GitLab manages for a project: the address an http
backend reads and writes a named state at.

## Public functions

### `gitlab__terraform_state__address`

Prints the address of the state named <name> that the GitLab at <host>
manages for the project at <path>, as the http backend takes it.

  gitlab__terraform_state__address gitlab.example.com group/sub/repo repo
  ->  https://gitlab.example.com/api/v4/projects/group%2Fsub%2Frepo/terraform/state/repo

Usage: gitlab__terraform_state__address <host> <path> <name>

## Private functions

- `__gitlab__terraform_state__encoded`

