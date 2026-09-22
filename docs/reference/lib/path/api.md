# lib/path/api.sh (module)

Questions about where a path sits, answered from its text alone: nothing here
touches the file system, so a path that does not exist yet gets the same
answer as one that does.

The arithmetic lives in paths.awk, a library an awk program loads ahead of
itself with a second -f, so a shell caller and an awk program place a path
the same way.

## Public functions

### `path__is_under`

Prints true when <folder>, a relative path of whole segments, is one of the
directories <path> sits under, false otherwise. <path> may be relative or
absolute.

  path__is_under adrs/0007-fragments/adr.md adrs              ->  true
  path__is_under /repo/docs/decisions/000034-a.md docs/decisions  ->  true
  path__is_under notes/adrs.md adrs                           ->  false

Usage: path__is_under <path> <folder>

## Private functions


