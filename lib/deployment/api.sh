#!/bin/sh

import "$SHELLOPS_DIR/lib/fingerprint/api.sh"

: <<'MODULE'
Deployment facade, shaped like the forge one (lib/forge/api.sh):
SHELLOPS_DEPLOY_TARGET selects one adaptor (the import case below is the
registry), and deployment_preview / deployment_production forward to
<selected>_preview / _production, which print the deployment URL. CI
jobs call the facade and never name a hosting platform.

usage:
  import "$SHELLOPS_DIR/lib/deployment/api.sh"
  deployment_preview <project-dir>
MODULE

# CONST: Named once so the fingerprint declaration reports the applied default.
__deployment_api__DEFAULT_TARGET="vercel"

: <<'PUB_FUN'
Returns the selected deployment target: SHELLOPS_DEPLOY_TARGET lowercased,
falling back to the module default.

usage: deployment_selected
PUB_FUN
deployment_selected() {
  printf '%s\n' "${SHELLOPS_DEPLOY_TARGET:-$__deployment_api__DEFAULT_TARGET}" \
    | tr '[:upper:]' '[:lower:]'
}

fingerprint_input "SHELLOPS_DEPLOY_TARGET=$__deployment_api__DEFAULT_TARGET"

case "$(deployment_selected)" in
  vercel)
    import "$SHELLOPS_DIR/lib/vercel/api.sh"
    ;;
  *)
    error "Unknown SHELLOPS_DEPLOY_TARGET value: $(deployment_selected). Expected 'vercel'."
    return 1
    ;;
esac

# CONST: Resolved once; the selection can't change mid-run.
__deployment_api__TARGET="$(deployment_selected)"

deployment_preview()     { "${__deployment_api__TARGET}_preview" "$@"; }
deployment_production()  { "${__deployment_api__TARGET}_production" "$@"; }
deployment_preview_url() { "${__deployment_api__TARGET}_preview_url" "$@"; }
