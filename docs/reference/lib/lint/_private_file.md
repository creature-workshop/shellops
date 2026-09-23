# lib/lint/_private_file.sh (fragment)

A file imported only by its own module is named with a leading _.

## Public functions

### `lint__private_file`

Prints each library file in <files...> that is imported only from its own
directory and whose name does not begin with _. A file nothing imports is
not judged. A plugin, a template and an entrypoint are not judged.

Usage: lint__private_file <opts> <files...>

## Private functions

- `__lint__private_file__scan`

