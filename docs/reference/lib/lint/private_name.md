# lib/lint/private_name.sh (module)

A private name in a library file is fully qualified: a function or a
constant begins with the module path, so a caller outside the module cannot
spell it, and a function's variable begins with the module path and then the
function's own name, so no two functions can collide.

## Public functions

### `lint__private_name`

Prints each private name in <files...> that is not fully qualified. A
library file's module path is the directories under lib/ or interpreter/
joined by __, and the barrel's stem, api, is never a segment of it. A
variable assigned in a function begins with __<module>__<function>__, the
function's own name once the module's spelling is dropped; a plugin role's
begins with __<plugin>_<role>__. A variable read in a function may be any of
the module's.

Usage: lint__private_name <opts> <files...>

## Private functions

- `__lint__private_name__scan`

