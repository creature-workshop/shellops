# lib/node/packages.sh (fragment)

npm packages as ops.lock tools, for the npm channel.

Each tool is installed into a home of its own with Node's bundled npm,
prefix-scoped: the package and its dependency tree land under that home's
node_modules and nothing goes global. A CLI package names the script its
executable runs and gets a shim of the tool's name onto PATH; a library
package gets no shim, and the lib that drives it asks node__package_modules
where to resolve it. Installed means the pinned version sits under the home,
which is how a library with nothing on PATH is a tool like any other.

The homes share one root -- NODE_PACKAGES_HOME when set, otherwise the
node-packages tool home lib/self derives -- so a CI job caches every npm tool
in one place. lib/node/api.sh loads this file and lends it node__assert_npm.

## Public functions

### `node__package_home`

Prints the home an npm-channel tool is installed under.

  node__package_home puppeteer-core                     ->  /home/me/.node-packages/puppeteer-core
  NODE_PACKAGES_HOME=/p/npm node__package_home vercel   ->  /p/npm/vercel

args:
  $1  The tool name, its ops.lock key

| Argument | Meaning |
| --- | --- |
| `$1` | The tool name, its ops.lock key |

### `node__package_modules`

Prints the node_modules directory a tool's package resolves from.

  node__package_modules puppeteer-core  ->  /home/me/.node-packages/puppeteer-core/node_modules

### `node__package_version`

Prints the version of the package installed under a tool's home, nothing when
there is none.

  node__package_version puppeteer-core puppeteer-core  ->  25.9.0

args:
  $1  The tool name
  $2  The npm package name

| Argument | Meaning |
| --- | --- |
| `$1` | The tool name |
| `$2` | The npm package name |

### `node__package_installed`

Prints true when the pinned version of the package is installed under the
tool's home, false for another version or none.

  node__package_installed puppeteer-core puppeteer-core 25.9.0  ->  true

args:
  $1  The tool name
  $2  The npm package name
  $3  The pinned version

| Argument | Meaning |
| --- | --- |
| `$1` | The tool name |
| `$2` | The npm package name |
| `$3` | The pinned version |

### `node__package_install`

Installs the pinned version of a package under the tool's home. A home
already holding that version is left alone; any other version is replaced in
place, so a home holds one version and nothing downstream has to choose.

  node__package_install puppeteer-core puppeteer-core 25.9.0

args:
  $1  The tool name
  $2  The npm package name
  $3  The version to install

| Argument | Meaning |
| --- | --- |
| `$1` | The tool name |
| `$2` | The npm package name |
| `$3` | The version to install |

### `node__package_uninstall`

Removes a tool's home and the package in it.

  node__package_uninstall puppeteer-core

### `node__package_shim`

Writes a shim of the tool's name that runs a script of the installed package
through whatever node is on PATH, and puts the shim's directory on PATH,
persistently via lib/self. Only that directory goes on PATH -- not
node_modules/.bin with every dependency's executables.

  node__package_shim vercel vercel dist/vc.js
  # /home/me/.node-packages/vercel/bin/vercel runs
  #   node_modules/vercel/dist/vc.js from beside itself

args:
  $1  The tool name, which names the shim
  $2  The npm package name
  $3  The script inside the package the executable runs

| Argument | Meaning |
| --- | --- |
| `$1` | The tool name, which names the shim |
| `$2` | The npm package name |
| `$3` | The script inside the package the executable runs |

### `node__write_shim`

Writes a shim into a package home's bin that runs a script under that home's
node_modules through whatever node is on PATH. The shim locates the script
from its own path rather than an absolute one, so a home that moves -- a CI
cache restored under another checkout path -- still runs.

  node__write_shim /p/npm/vercel vercel vercel/dist/vc.js
  # /p/npm/vercel/bin/vercel

args:
  $1  The package home, holding node_modules
  $2  The shim's name
  $3  The script's path under node_modules

| Argument | Meaning |
| --- | --- |
| `$1` | The package home, holding node_modules |
| `$2` | The shim's name |
| `$3` | The script's path under node_modules |

## Private functions

- `__node__packages_root`

