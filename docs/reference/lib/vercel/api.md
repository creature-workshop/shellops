# lib/vercel/api.sh (module)

Vercel deployment adaptor.

Implements the deployment contract (lib/deployment/api.sh) for Vercel:
each deploy pulls the project's remote config, builds in the pipeline,
and uploads the prebuilt output, printing the deployment URL. Auth is
VERCEL_TOKEN (secret) plus VERCEL_ORG_ID/VERCEL_PROJECT_ID from the
environment; the CLI reads the pair itself and the token is passed
explicitly.

## Public functions

### `vercel__install_cli`

Installs the pinned CLI under the CLI home and shims `vercel` onto
PATH, persistently via lib/self. Node's bundled npm materializes the
CLI's dependency tree (the package declares dozens of unbundled runtime
deps, so a bare tarball cannot run), prefix-scoped under the CLI home —
nothing global, nothing on PATH beyond the shim. The ecosystem's own
resolver for the ecosystem's tree, the way cargo is for a crate.

usage: vercel__install_cli "59.10.0"

### `vercel__uninstall_cli`

Removes the CLI home, taking every installed CLI version with it.

usage: vercel__uninstall_cli

### `vercel__assert_cli`

Asserts that the vercel CLI is available. Returns 1 with a hint pointing
at the ops.lock entry that provisions it if it is missing.

usage: vercel__assert_cli

### `vercel__require_env`

Asserts the full Vercel deploy environment, naming every missing
variable before failing.

usage: vercel__require_env

### `vercel__preview`

Deploys the project as a preview and prints the deployment URL.

usage: vercel__preview <project-dir>

### `vercel__production`

Deploys the project to production and prints the deployment URL.

usage: vercel__production <project-dir>

### `vercel__preview_url`

Prints the deployment URL out of a deploy's captured output: the last
https line, which is how the CLI reports the deployment it created.
Prints nothing when no such line exists.

usage: vercel__preview_url "$output"

## Private functions

- `__vercel__cli_home`
- `__vercel__write_shim`
- `__vercel__export_cli_env`

