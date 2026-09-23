# lib/process/api.sh (module)

Processes on this host: whether one is still there to be signalled.

## Public functions

### `process__alive`

Prints true when a process with pid $1 is running and this process may
signal it, false otherwise: gone, ended and waiting only to be collected, or
another user's, which to a watcher is the same as gone. Sends nothing;
kill's null signal only asks, and the process table says whether what
answers still runs.

  process__alive "$$"   -> true

args:
  $1  A process id

| Argument | Meaning |
| --- | --- |
| `$1` | A process id |

## Private functions

- `__process__signallable`
- `__process__uncollected`

