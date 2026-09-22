# lib/node/api.sh (module)

Node.js project automation API.

Provides Node toolchain installation plus the package-manager-aware
dependency install and package.json script runs used by CI jobs. The
package manager itself (pnpm/yarn) is provisioned through corepack, which
ships with Node and activates the exact version package.json pins.

The file is one unit rather than sections: toolchain provisioning,
package-manager activation, and project operations are the stages one CI
job runs in order, and each exists for the next. npm packages installed as
ops.lock tools are another concern and live in lib/node/packages.sh, loaded
here so one import brings the whole module.

## Public functions

### `node_install_fnm`

Downloads the fnm binary release for the host platform into the fnm home
and adds it to PATH, persistently via lib/self.

  node_install_fnm "1.39.0"

### `node_uninstall_fnm`

Removes the fnm home, taking every fnm-managed Node version with it.

  node_uninstall_fnm

### `node_install_node`

Installs a Node version through fnm and makes it the default. The default
alias's bin dir goes onto PATH, persistently via lib/self, so later job
steps reach node without any fnm environment of their own. The alias is
relinked relative to the fnm home, so the home can move with a CI cache.

  node_install_node "24.20.0"

### `node_uninstall_node`

Removes a Node version from fnm's store.

  node_uninstall_node "24.20.0"

### `node_assert_fnm`

Asserts that the fnm binary is available. Returns 1 with a hint pointing
at the ops.lock entry that provisions it if it is missing.

  node_assert_fnm

### `node_assert_node`

Asserts that the node binary is available. Returns 1 with a hint pointing
at the ops.lock entry that provisions it if it is missing.

  node_assert_node

### `node_assert_npm`

Asserts that the npm binary is available. Returns 1 with a hint: npm is
not a standalone tool, it ships with Node.

usage: node_assert_npm

### `node_package_manager`

Prints the package manager the project's lockfile commits it to.

  node_package_manager path/to/project  ->  pnpm

Recognizes pnpm-lock.yaml (pnpm), yarn.lock (yarn), and package-lock.json
(npm). A project with no recognized lockfile fails: CI installs must be
reproducible, and only a lockfile makes them so.

### `node_prepare_package_manager`

Activates the package manager version package.json pins via corepack.

Corepack ships with Node and reads the `packageManager` field; activating
through it is what makes the pnpm/yarn on PATH the pinned version rather
than whatever the image happens to carry. A project without a
`packageManager` field is left on the bundled npm, which needs no
activation.

  node_prepare_package_manager path/to/project

### `node_install_deps`

Installs the project's dependencies exactly as the lockfile records them.

Dispatches on node_package_manager; every branch refuses to update the
lockfile, so a drifted package.json fails the job instead of silently
rewriting the pin.

  node_install_deps path/to/project

### `node_run_script`

Runs a package.json script through the project's own package manager.

  node_run_script path/to/project lint

### `node_lint`

*Undocumented.*

### `node_build`

*Undocumented.*

## Private functions

- `__node__fnm_home`
- `__node__relink_default_alias`
- `__node__fnm_already_installed`
- `__node__fnm_asset_name`
- `__node__download_and_unzip`
- `__node__export_fnm_env`
- `__node__package_manager_pin`
- `__node__install_deps_pnpm`
- `__node__install_deps_yarn`
- `__node__install_deps_npm`

## Constants and variables

### `__node__PACKAGE_MANAGER` (private constant)

The package manager a project's lockfile commits it to; node_package_manager
answers one and node_install_deps dispatches on it.

