# lib/agents/headless/process.sh (fragment)

Starting a headless run's process and reading it back: the CLI goes into the
background under the recorder beside this file, detached where the system
allows it, and what the run directory holds afterwards says whether it is
still going, finished, failed or was stopped.

## Public functions

### `agents__headless__start`

Starts the CLI over the run, keeping the prompt beside it: the run directory
is made, the prompt written into it, and the arguments $3 run in the
background with the key in the environment. Prints nothing; the run directory
is where the run's state appears.

args:
  $1  The adaptor's context
  $2  The run ({dir, prompt, cwd, key})
  $3  The command and its arguments, as an array

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run ({dir, prompt, cwd, key}) |
| `$3` | The command and its arguments, as an array |

## Private functions

- `__agents__headless__spawn`
- `__agents__headless__pid`
- `__agents__headless__status`
- `__agents__headless__exit_status`
- `__agents__headless__live_status`
- `__agents__headless__exit_code`
- `__agents__headless__kill`

