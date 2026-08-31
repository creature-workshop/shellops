#!/bin/sh
import \
  "$SHELLOPS_DIR/lib/env/api.sh" \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/self/api.sh"

: <<'DOC'
Vercel deployment adaptor.

Implements the deployment contract (lib/deployment/api.sh) for Vercel:
each deploy pulls the project's remote config, builds in the pipeline,
and uploads the prebuilt output, printing the deployment URL. Auth is
VERCEL_TOKEN (secret) plus VERCEL_ORG_ID/VERCEL_PROJECT_ID from the
environment; the CLI reads the pair itself and the token is passed
explicitly.
DOC

fingerprint_secret VERCEL_TOKEN
fingerprint_input VERCEL_ORG_ID
fingerprint_input VERCEL_PROJECT_ID

VERCEL_REGISTRY_BASE_URL="https://registry.npmjs.org/vercel/-"

: <<'DOC'
Downloads the pinned CLI tarball from the npm registry (no npm in the
install path) and shims `vercel` onto PATH, persistently via lib/self.
The shim runs on whatever node PATH carries; installing needs no Node.

usage: vercel_install_cli "59.10.0"
DOC
vercel_install_cli() {
  __vercel_install_cli__version="${1:?usage: vercel_install_cli <version>}"
  __vercel_install_cli__dir="$(__vercel__cli_home)/vercel-${__vercel_install_cli__version}"

  if [ -x "$__vercel_install_cli__dir/bin/vercel" ]; then
    log "vercel CLI $__vercel_install_cli__version already installed"
    __vercel__export_cli_env "$__vercel_install_cli__dir"
    return
  fi

  __vercel_install_cli__url="${VERCEL_REGISTRY_BASE_URL}/vercel-${__vercel_install_cli__version}.tgz"

  log "downloading vercel CLI ${__vercel_install_cli__version} from ${__vercel_install_cli__url}"
  __vercel__download_and_extract "$__vercel_install_cli__url" "$__vercel_install_cli__dir"
  __vercel__write_shim "$__vercel_install_cli__dir"
  __vercel__export_cli_env "$__vercel_install_cli__dir"
  log "vercel CLI ready at $__vercel_install_cli__dir/bin/vercel"
}

: <<'DOC'
Removes the CLI home, taking every installed CLI version with it.

usage: vercel_uninstall_cli
DOC
vercel_uninstall_cli() {
  __vercel_uninstall_cli__home="$(__vercel__cli_home)"

  if [ -d "$__vercel_uninstall_cli__home" ]; then
    log "removing the vercel CLI"
    rm -rf "$__vercel_uninstall_cli__home"
  else
    log "vercel CLI not installed, nothing to remove"
  fi
}

__vercel__cli_home() {
  echo "${VERCEL_CLI_HOME:-${HOME}/.vercel-cli}"
}

__vercel__download_and_extract() {
  mkdir -p "$2"
  __vercel__download_and_extract__tmpfile="$(mktemp)"

  if ! http_download "$1" "$__vercel__download_and_extract__tmpfile"; then
    return 1
  fi

  tar -xzf "$__vercel__download_and_extract__tmpfile" -C "$2"
  rm -f "$__vercel__download_and_extract__tmpfile"
}

: <<'DOC'
Writes the `vercel` shim into the install dir's bin. The npm tarball's
bin entry is dist/vc.js inside its package/ root; the shim execs it
through whatever node is on PATH.
DOC
__vercel__write_shim() {
  mkdir -p "$1/bin"
  printf '#!/bin/sh\nexec node "%s/package/dist/vc.js" "$@"\n' "$1" \
    > "$1/bin/vercel"
  chmod +x "$1/bin/vercel"
}

__vercel__export_cli_env() {
  export PATH="$1/bin:${PATH}"
  self_add_persistent_path "$1/bin"
}

: <<'DOC'
Asserts that the vercel CLI is available. Returns 1 with a hint pointing
at the ops.lock entry that provisions it if it is missing.

usage: vercel_assert_cli
DOC
vercel_assert_cli() {
  if command -v vercel >/dev/null 2>&1; then
    return 0
  fi

  error "vercel is not installed"
  hint "Provision it with: shell/ops install vercel"
  hint ""
  hint "To pin your own version, add it to your ops.lock:"
  hint ""
  hint '  "script": {'
  hint '    "vercel": {'
  hint '      "version": "<version>"'
  hint '    }'
  hint '  }'
  hint ""
  hint "The CLI runs on Node; provision that with the node tool."
  return 1
}

: <<'DOC'
Asserts the full Vercel deploy environment, naming every missing
variable before failing.

usage: vercel_require_env
DOC
vercel_require_env() {
  env_require VERCEL_TOKEN VERCEL_ORG_ID VERCEL_PROJECT_ID
}

: <<'DOC'
Deploys the project as a preview and prints the deployment URL.

usage: vercel_preview <project-dir>
DOC
vercel_preview() {
  __vercel_preview__project_dir="${1:?usage: vercel_preview <project-dir>}"

  vercel_assert_cli || return 1
  vercel_require_env || return 1
  (
    cd "$__vercel_preview__project_dir" || exit
    vercel pull --yes --environment=preview --token "$VERCEL_TOKEN"
    vercel build --token "$VERCEL_TOKEN"
    vercel deploy --prebuilt --token "$VERCEL_TOKEN"
  )
}

: <<'DOC'
Deploys the project to production and prints the deployment URL.

usage: vercel_production <project-dir>
DOC
vercel_production() {
  __vercel_production__project_dir="${1:?usage: vercel_production <project-dir>}"

  vercel_assert_cli || return 1
  vercel_require_env || return 1
  (
    cd "$__vercel_production__project_dir" || exit
    vercel pull --yes --environment=production --token "$VERCEL_TOKEN"
    vercel build --prod --token "$VERCEL_TOKEN"
    vercel deploy --prebuilt --prod --token "$VERCEL_TOKEN"
  )
}
