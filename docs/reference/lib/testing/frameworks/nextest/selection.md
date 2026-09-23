# lib/testing/frameworks/nextest/selection.sh (module)

Narrowing a nextest run to the packages cargo's selection picked: the whole
workspace is still built, and only the run is filtered. Shared with every
runner that drives its tests through nextest.

## Public functions

### `testing__frameworks__nextest__selection_args`

Prints the arguments narrowing a nextest run to the given packages, one per
line (-E, then the filterset), or nothing for an empty selection, which runs
the whole workspace.

  testing__frameworks__nextest__selection_args '["alpha","zeta"]'  ->  -E
                                                    package(alpha) | package(zeta)

args:
  $1  Package names (struct array)

| Argument | Meaning |
| --- | --- |
| `$1` | Package names (struct array) |

## Private functions

- `__testing__frameworks__nextest__package_term`
- `__testing__frameworks__nextest__filterset`

