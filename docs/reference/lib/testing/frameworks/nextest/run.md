# lib/testing/frameworks/nextest/run.sh (module)

Making a nextest run for a suite: the arguments every run takes, and the cargo
invocation itself. Shared with every runner that drives its tests through
nextest, so they cannot disagree on how a run is made.

## Private functions

`__nextest__run_args`, `__nextest__run`

