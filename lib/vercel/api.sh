#!/bin/sh
import \
  "$SHELLOPS_DIR/lib/env/api.sh" \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/node/api.sh" \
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

: <<'DOC'
Installs the pinned CLI under the CLI home and shims `vercel` onto
PATH, persistently via lib/self. Node's bundled npm materializes the
CLI's dependency tree (the package declares dozens of unbundled runtime
deps, so a bare tarball cannot run), prefix-scoped under the CLI home —
nothing global, nothing on PATH beyond the shim. The ecosystem's own
resolver for the ecosystem's tree, the way cargo is for a crate.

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

  node_assert_npm || return 1
  log "installing vercel CLI ${__vercel_install_cli__version}"
  mkdir -p "$__vercel_install_cli__dir"
  npm install \
    --prefix "$__vercel_install_cli__dir" \
    --no-fund \
    --no-audit \
    "vercel@${__vercel_install_cli__version}"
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
  echo "${VERCEL_CLI_HOME:-$(self_tool_home .vercel-cli)}"
}

: <<'DOC'
Writes the `vercel` shim into the install dir's bin. The package's bin
entry is dist/vc.js; the shim execs it through whatever node is on
PATH, and only the shim's dir goes on PATH — not node_modules/.bin
with every dependency's binaries.
DOC
__vercel__write_shim() {
  mkdir -p "$1/bin"
  printf '#!/bin/sh\nexec node "%s/node_modules/vercel/dist/vc.js" "$@"\n' "$1" \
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

: <<'DOC'
Prints the deployment URL out of a deploy's captured output: the last
https line, which is how the CLI reports the deployment it created.
Prints nothing when no such line exists.

usage: vercel_preview_url "$output"
DOC
vercel_preview_url() {
  printf '%s\n' "$1" \
    | grep -E '^https://' \
    | tail -n 1 \
    || true
}
