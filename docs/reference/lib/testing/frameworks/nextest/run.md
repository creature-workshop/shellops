# lib/testing/frameworks/nextest/run.sh (module)

Making a nextest run for a suite: the arguments every run takes, and the cargo
invocation itself. Shared with every runner that drives its tests through
nextest, so they cannot disagree on how a run is made.

## Public functions

### `testing__frameworks__nextest__run_args`

Prints the arguments every nextest run of the suite takes, one per line: the
whole workspace, the profile, the tool config that defines it, a selection
reaching no test as a warning rather than a failure (as it is under cargo
test), and the suite's manifest when it names one.

args:
  $1  The effective suite config

| Argument | Meaning |
| --- | --- |
| `$1` | The effective suite config |

## Private functions

- `__testing__frameworks__nextest__run`

