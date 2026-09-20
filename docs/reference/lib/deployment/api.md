# lib/deployment/api.sh (module)

Deployment facade, shaped like the forge one (lib/forge/api.sh):
SHELLOPS_DEPLOY_TARGET selects one adaptor (the import case below is the
registry), and deployment_preview / deployment_production forward to
<selected>_preview / _production, which print the deployment URL. CI
jobs call the facade and never name a hosting platform.

usage:
  import "$SHELLOPS_DIR/lib/deployment/api.sh"
  deployment_preview <project-dir>

## Public functions

### `deployment_selected`

Returns the selected deployment target: SHELLOPS_DEPLOY_TARGET lowercased,
falling back to the module default.

usage: deployment_selected

### `deployment_preview`

*Undocumented.*

### `deployment_production`

*Undocumented.*

### `deployment_preview_url`

*Undocumented.*

## Private functions


## Constants and variables

### `__deployment_api__DEFAULT_TARGET` (private constant)

Named once so the fingerprint declaration reports the applied default.

### `__deployment_api__TARGET` (private constant)

Resolved once; the selection can't change mid-run.

