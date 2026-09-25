# lib/testing/trace/location.sh (module)

Where the trace map lives: in git, as a note on the commit it was recorded
at, under a notes ref of its own that a traced run pushes and a review
pipeline fetches; and in a directory under the tree, where a run writes it
first and a map recorded off any commit stays. A run keeps the map in both
places after every file it traces, so a run cut short leaves the map it
had. The newest map is the one noted on the head's own history, and the
directory answers only when no note does. Every map is held to one schema
on both sides.

## Public functions

### `testing__trace__dir`

The directory maps are written to and read from. Defaults under .ops, the
project-root home for what shellops generates; TESTING_TRACE_DIR points it
somewhere else, a scratch directory holding a map someone downloaded.

Usage: testing__trace__dir

### `testing__trace__notes_ref`

Prints the notes ref maps are kept under in git.

Usage: testing__trace__notes_ref   # -> refs/notes/testing-trace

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

### `testing__trace__noted_map`

Prints the map noted on the newest commit of the checked-out head's history
that carries one, or nothing: when no commit on that history carries a
note, when the notes ref has not been fetched, or when $PROJ is not a
repository. A note the schema rejects is nothing, with a warning.

Usage: map="$(testing__trace__noted_map)"

### `testing__trace__latest_map`

Prints the newest map there is: the one noted on the head's history, else
the newest the directory holds that the schema accepts, else nothing. A
directory map that does not read is skipped with a warning rather than
taken as the newest.

Usage: map="$(testing__trace__latest_map)"

### `testing__trace__map_path`

Prints the file <map> is written as: under the map directory, named for
when and where it was recorded, so every write of one run's map lands on
one file.

  testing__trace__map_path "$map"  ->  /p/.ops/testing-trace/20260918T200000Z-9fa43442.json

args:
  $1  The map (from testing__trace__map)

Usage: testing__trace__map_path "$map"

| Argument | Meaning |
| --- | --- |
| `$1` | The map (from testing__trace__map) |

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

### `testing__trace__keep`

Keeps <map> as the result of the run so far: written to the map directory,
and noted on the commit it names when it names one. Quiet, since a run
calls it after every file it traces. Refuses a map the schema rejects,
leaving what was kept before it standing, and fails when either write
does.

args:
  $1  The map (from testing__trace__map)

Usage: testing__trace__keep "$map"

| Argument | Meaning |
| --- | --- |
| `$1` | The map (from testing__trace__map) |

### `testing__trace__note_emit`

Attaches <map> to the commit it was recorded at as its note under the notes
ref, replacing the note that commit carried, and prints the commit. Refuses
a map the schema rejects and one that names no commit, since a note has
nowhere to go. Pushing the ref is the caller's, so a run off CI keeps its
note local.

args:
  $1  The map (from testing__trace__map)

Usage: testing__trace__note_emit "$map"

| Argument | Meaning |
| --- | --- |
| `$1` | The map (from testing__trace__map) |

### `testing__trace__notes_fetch`

Fetches the notes ref from the remote <remote> (origin by default) into
this clone, so the maps recorded elsewhere are readable here. A remote that
holds no notes yet is nothing to fetch; a remote that cannot be asked is a
failure.

Usage: testing__trace__notes_fetch [remote]

### `testing__trace__notes_push`

Pushes the notes ref to the remote <remote> (origin by default), so the maps
this clone noted reach every clone. A clone that holds no notes has nothing
to push, and that is not a failure; a remote that refuses the push is.

Usage: testing__trace__notes_push [remote]

## Private functions

- `__testing__trace__valid`
- `__testing__trace__refuse_invalid`
- `__testing__trace__filename`
- `__testing__trace__latest_dir_map`
- `__testing__trace__write_file`
- `__testing__trace__note_commit`
- `__testing__trace__write_note`

## Constants and variables

### `__testing__trace__DIR_NAME` (private constant)

The name of the directory maps live in, by which a map is recognised
wherever a job's tree put that directory.

### `__testing__trace__NOTES_REF` (private constant)

The notes ref a map is kept under in git, one note per commit a map was
recorded at.

