# lib/envrc/api.sh (module)

API for getting and setting managed information in the project's environment settings

## Public functions

### `envrc_get`

  Gets a particular variable from the project environment

  Usage: envrc_get <key>

### `envrc_set`

  Sets a variable in the project environment.

  Usage: envrc_set <key> <value>

## Private functions

`__envrc_api__get_managed_section`, `__envrc_api__load_variables`, `__envrc_api__save_variables`, `__envrc_api__exists_in_managed_block`

