# lib/env/api.sh (module)

Environment preflight API.

Asserts required environment variables before a job spends any work,
naming every missing one instead of failing on the first.

## Public functions

### `env_require`

Asserts that every named variable is set and non-empty, reporting each
missing one before failing.

usage: env_require VERCEL_TOKEN VERCEL_ORG_ID

## Private functions

- `__env__collect_missing`
- `__env__report_missing`

