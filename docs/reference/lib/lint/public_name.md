# lib/lint/public_name.sh (module)

A public name in a library file begins with that file's module path.

## Public functions

### `lint__public_name`

Prints each public definition in <files...> that does not begin with the
file's module path. A library file's module path is the directories under
lib/ or interpreter/ joined by __, and api is never a segment of it. A name
that begins with __ is private, and one that begins with @ is a role.

Usage: lint__public_name <opts> <files...>

## Private functions

- `__lint__public_name__scan`

