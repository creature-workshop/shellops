# lib/testing/frameworks.sh (module)

Finds and loads every test framework runner.

A runner lives in lib/testing/frameworks/<id>/<id>.runner.op.sh as a
@runner.<id> plugin. Sourcing this file finds them all, imports each one and
loads it under the id its filename carries. Nothing lists the runners
anywhere: to add one, add the file. The files load in sorted path order, so
the registry reads the same on every machine.

## Public functions

### `testing__load_runners`

Finds every *.runner.op.sh under <root>, imports each and loads the runner it
defines under the id its filename carries, in sorted path order. Fails when a
plugin does not load.

Usage: testing__load_runners <root>

### `testing__runner_id_of`

Prints the runner id a plugin <file> carries: its filename without the
directory and without the .runner.op.sh suffix.

    testing__runner_id_of lib/testing/frameworks/nextest/nextest.runner.op.sh  ->  nextest

## Private functions

- `__testing__frameworks__load_each`

