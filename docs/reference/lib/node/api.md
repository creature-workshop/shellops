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

### `node__install_fnm`

Downloads the fnm binary release for the host platform into the fnm home
and adds it to PATH, persistently via lib/self.

  node__install_fnm "1.39.0"

### `node__uninstall_fnm`

Removes the fnm home, taking every fnm-managed Node version with it.

  node__uninstall_fnm

### `node__install_node`

Installs a Node version through fnm and makes it the default. The default
alias's bin dir goes onto PATH, persistently via lib/self, so later job
steps reach node without any fnm environment of their own. The alias is
relinked relative to the fnm home, so the home can move with a CI cache.

  node__install_node "24.20.0"

### `node__uninstall_node`

Removes a Node version from fnm's store.

  node__uninstall_node "24.20.0"

### `node__assert_fnm`

Asserts that the fnm binary is available. Returns 1 with a hint pointing
at the ops.lock entry that provisions it if it is missing.

  node__assert_fnm

### `node__assert_node`

Asserts that the node binary is available. Returns 1 with a hint pointing
at the ops.lock entry that provisions it if it is missing.

  node__assert_node

### `node__assert_npm`

Asserts that the npm binary is available. Returns 1 with a hint: npm is
not a standalone tool, it ships with Node.

usage: node__assert_npm

### `node__package_manager`

Prints the package manager the project's lockfile commits it to.

  node__package_manager path/to/project  ->  pnpm

Recognizes pnpm-lock.yaml (pnpm), yarn.lock (yarn), and package-lock.json
(npm). A project with no recognized lockfile fails: CI installs must be
reproducible, and only a lockfile makes them so.

### `node__prepare_package_manager`

Activates the package manager version package.json pins via corepack.

Corepack ships with Node and reads the `packageManager` field; activating
through it is what makes the pnpm/yarn on PATH the pinned version rather
than whatever the image happens to carry. A project without a
`packageManager` field is left on the bundled npm, which needs no
activation.

  node__prepare_package_manager path/to/project

### `node__install_deps`

Installs the project's dependencies exactly as the lockfile records them.

Dispatches on node__package_manager; every branch refuses to update the
lockfile, so a drifted package.json fails the job instead of silently
rewriting the pin.

  node__install_deps path/to/project

### `node__run_script`

Runs a package.json script through the project's own package manager.

  node__run_script path/to/project lint

### `node__lint`

*Undocumented.*

### `node__build`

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

The package manager a project's lockfile commits it to; node__package_manager
answers one and node__install_deps dispatches on it.

