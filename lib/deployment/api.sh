#!/bin/sh

import "$SHELLOPS_DIR/lib/fingerprint/api.sh"

: <<'MODULE'
Deployment facade, shaped like the forge one (lib/forge/api.sh):
SHELLOPS_DEPLOY_TARGET selects one adaptor (the import case below is the
registry), and deployment__preview / deployment__production forward to
<selected>__preview / __production, which print the deployment URL. CI
jobs call the facade and never name a hosting platform.

usage:
  import "$SHELLOPS_DIR/lib/deployment/api.sh"
  deployment__preview <project-dir>
MODULE

# CONST: Named once so the fingerprint declaration reports the applied default.
__deployment__DEFAULT_TARGET="vercel"

: <<'PUB_FUN'
Returns the selected deployment target: SHELLOPS_DEPLOY_TARGET lowercased,
falling back to the module default.

usage: deployment__selected
PUB_FUN
deployment__selected() {
  printf '%s\n' "${SHELLOPS_DEPLOY_TARGET:-$__deployment__DEFAULT_TARGET}" \
    | tr '[:upper:]' '[:lower:]'
}

fingerprint__input "SHELLOPS_DEPLOY_TARGET=$__deployment__DEFAULT_TARGET"

case "$(deployment__selected)" in
  vercel)
    import "$SHELLOPS_DIR/lib/vercel/api.sh"
    ;;
  *)
    error "Unknown SHELLOPS_DEPLOY_TARGET value: $(deployment__selected). Expected 'vercel'."
    return 1
    ;;
esac

# CONST: Resolved once; the selection can't change mid-run.
__deployment__TARGET="$(deployment__selected)"

deployment__preview()     { "${__deployment__TARGET}__preview" "$@"; }
deployment__production()  { "${__deployment__TARGET}__production" "$@"; }
deployment__preview_url() { "${__deployment__TARGET}__preview_url" "$@"; }
