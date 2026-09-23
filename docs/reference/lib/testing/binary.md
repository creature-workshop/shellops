# lib/testing/binary.sh (module)

Resolving the binary a test framework runner executes.

Every runner prefers copies it can pin — the project's vendored or
package-managed copy first — over whatever PATH happens to hold. This
is that preference order as a single primitive, so each runner states
only its candidate list.

## Public functions

### `testing__resolve_binary`

Echoes the first executable among the candidate paths, falling back to a
PATH lookup of the name; echoes nothing and returns 1 when none resolves.

  testing__resolve_binary vitest "$PROJ/node_modules/.bin/vitest"
    ->  /proj/node_modules/.bin/vitest

args:
  $1    The binary name for the PATH fallback.
  $2..  Candidate paths, most preferred first.

| Argument | Meaning |
| --- | --- |
| `$1` | The binary name for the PATH fallback. |
| `$2..` | Candidate paths, most preferred first. |

## Private functions


