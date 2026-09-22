# lib/deployment/api.sh (module)

Deployment facade, shaped like the forge one (lib/forge/api.sh):
SHELLOPS_DEPLOY_TARGET selects one adaptor (the import case below is the
registry), and deployment__preview / deployment__production forward to
<selected>__preview / __production, which print the deployment URL. CI
jobs call the facade and never name a hosting platform.

usage:
  import "$SHELLOPS_DIR/lib/deployment/api.sh"
  deployment__preview <project-dir>

## Public functions

### `deployment__selected`

Returns the selected deployment target: SHELLOPS_DEPLOY_TARGET lowercased,
falling back to the module default.

usage: deployment__selected

### `deployment__preview`

*Undocumented.*

### `deployment__production`

*Undocumented.*

### `deployment__preview_url`

*Undocumented.*

## Private functions


## Constants and variables

### `__deployment__DEFAULT_TARGET` (private constant)

Named once so the fingerprint declaration reports the applied default.

### `__deployment__TARGET` (private constant)

Resolved once; the selection can't change mid-run.

