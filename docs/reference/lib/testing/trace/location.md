# lib/testing/trace/location.sh (module)

Where the trace map lives: the directory a traced run writes it to and the
scorecard reads it from, the name that keeps a directory of maps in the
order they were recorded, and the schema every map is held to on both
sides.

  testing__trace__dir          the map directory
  testing__trace__read         the map at a path, held to the schema
  testing__trace__map_emit     write a map there, held to the schema
  testing__trace__map_files    the map files, oldest first
  testing__trace__latest_map   the newest map that reads

## Public functions

### `testing__trace__dir`

The directory maps are written to and read from. Defaults under .ops, the
project-root home for what shellops generates; TESTING_TRACE_DIR points it
somewhere else, a CI cache path or a scratch directory holding a map
someone downloaded.

Usage: testing__trace__dir

### `testing__trace__read`

Prints the map at <path>, and returns non-zero without printing when the
file does not parse or the schema rejects it.

args:
  $1  The map file

Usage: testing__trace__read <path>

| Argument | Meaning |
| --- | --- |
| `$1` | The map file |

### `testing__trace__map_files`

The map files in the map directory, one path per line, oldest first. No
maps is no output.

Usage: testing__trace__map_files

### `testing__trace__latest_map`

Prints the newest map the directory holds that the schema accepts, or
nothing when it holds none. A map that does not read is skipped with a
warning rather than taken as the newest.

Usage: map="$(testing__trace__latest_map)"

### `testing__trace__map_emit`

Writes <map> to the map directory and prints the file it wrote. Refuses a
map the schema rejects, and fails when the directory cannot be written:
unlike a run's record, a map nobody can read is the whole result of the run
that made it.

args:
  $1  The map (from testing__trace__map)

Usage: testing__trace__map_emit "$map"

| Argument | Meaning |
| --- | --- |
| `$1` | The map (from testing__trace__map) |

## Private functions

- `__testing__trace__valid`
- `__testing__trace__filename`

## Constants and variables

### `__testing__trace__DIR_NAME` (private constant)

The name of the directory maps live in, by which a map is recognised
wherever a job's tree put that directory.

