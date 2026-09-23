# lib/terraform/api.sh (module)

Running terraform over a directory of configuration: whether the binary is
on PATH, an http backend initialised at a state address with its lock
beside it, the credentials that backend reads from the environment, and a
plan or an apply that takes no input.

## Public functions

### `terraform__available`

Prints true when terraform is on PATH, false when it is not.

Usage: terraform__available

### `terraform__http_credentials`

Hands the http backend the user and the password it authenticates with,
through the variables terraform reads on every command, so neither is
written under the configuration directory the way a backend-config value
is.

  terraform__http_credentials blizz "$GITLAB_TOKEN"

Usage: terraform__http_credentials <user> <password>

### `terraform__init_http_backend`

Initialises the configuration in <dir> against the http backend at
<address>, locked through <address>/lock with POST and DELETE, the way
GitLab's managed state takes it. A directory initialised against another
backend before is reconfigured.

  terraform__init_http_backend infra https://gitlab.example.com/api/v4/projects/1/terraform/state/repo

Usage: terraform__init_http_backend <dir> <address>

### `terraform__plan`

Plans the configuration in <dir> without applying it, taking no input.

Usage: terraform__plan <dir>

### `terraform__apply`

Applies the configuration in <dir>, taking no input and asking nothing.

Usage: terraform__apply <dir>

## Private functions

- `__terraform__on_path`

