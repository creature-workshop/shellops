# lib/lint/private_name.sh (module)

A private name in a library file begins with its owner's path: a function or
a constant with the module's, so a caller outside the module cannot spell it,
and a function's variable with the function's.

## Public functions

### `lint__private_name`

Prints each private name in <files...> that does not begin with its owner's
path. A library file's module path is the directories under lib/ or
interpreter/ joined by __, and api is never a segment of it. A variable
assigned in a function begins with __<function>__; a plugin role's is
__<plugin>_<role>__. A variable read in a function may also be the module's.

Usage: lint__private_name <opts> <files...>

## Private functions

`__lint__private_name__scan`

