# lib/lint/private_name.sh (module)

A private name in a library file begins with that file's module path, so a
caller outside the module cannot spell it.

## Public functions

### `lint__private_name`

Prints each private name in <files...> that does not begin with the file's
module path. A library file's module path is the directories under lib/ or
interpreter/ joined by __. A plugin role's bindings stay __<plugin>_<role>__.

Usage: lint__private_name <opts> <files...>

## Private functions

`__lint__private_name__scan`

