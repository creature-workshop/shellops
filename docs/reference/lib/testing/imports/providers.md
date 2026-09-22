# lib/testing/imports/providers.sh (fragment)

Finds and loads every import provider.

A provider lives in a file named <id>.imports.op.sh somewhere under lib/.
Sourcing this file finds them all, imports each one and registers it under
the id in its filename. Nothing lists the providers anywhere: to add one, add
the file. A dialect composes over a vocabulary plugin by calling its roles
when asked, so the order the files are found in never matters.

## Public functions

### `testing__imports__load_providers`

Finds every *.imports.op.sh under <root>, imports each and registers it under
the id its filename carries, in sorted path order. Fails when a plugin does
not load.

Usage: testing__imports__load_providers <root>

### `testing__imports__provider_id_of`

Prints the provider id a plugin <file> carries: its filename without the
directory and without the .imports.op.sh suffix.

    testing__imports__provider_id_of lib/testing/imports/shell/shell.imports.op.sh  ->  shell

## Private functions

- `__testing__imports__providers__load_each`

