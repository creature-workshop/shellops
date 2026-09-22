# lib/lint/checks.sh (fragment)

Finds and loads every lint check.

A check lives in a file named <name>.check.op.sh somewhere under lib/. Sourcing
this file finds them all, imports each one and registers it under the name in
its filename. Nothing lists the checks anywhere: to add one, add the file. The
files load in sorted path order, so the checks run and --list prints in the
same order on every machine.

## Public functions

### `lint__load_checks`

Finds every *.check.op.sh under <root>, imports each and registers it under
the name its filename carries, in sorted path order. Fails when a plugin does
not load.

Usage: lint__load_checks <root>

### `lint__check_name_of`

Prints the check name a plugin <file> carries: its filename without the
directory and without the .check.op.sh suffix.

    lint__check_name_of lib/lint/doc-comment.check.op.sh  ->  doc-comment

## Private functions

- `__lint__checks__load_each`

