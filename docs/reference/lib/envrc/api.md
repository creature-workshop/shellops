# lib/envrc/api.sh (module)

API for getting and setting managed information in the project's environment settings

## Public functions

### `envrc__get`

  Gets a particular variable from the project environment

  Usage: envrc__get <key>

### `envrc__set`

  Sets a variable in the project environment.

  Usage: envrc__set <key> <value>

## Private functions

- `__envrc__get_managed_section`
- `__envrc__load_variables`
- `__envrc__save_variables`
- `__envrc__exists_in_managed_block`

