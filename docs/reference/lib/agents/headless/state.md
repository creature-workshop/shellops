# lib/agents/headless/state.sh (fragment)

Where a headless run's state lives, and what the run options say about it:
the adaptor's own block of the options, the directory tree
<state>/<agent>/<run>/ underneath, and the ids naming each level of it.

## Public functions

### `agents__headless__check_options`

Checks the adaptor's block of the run options $2 against the adaptor's
options schema, failing on a key the adaptor does not understand rather than
dropping it.

args:
  $1  The adaptor's context
  $2  The run options

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |

### `agents__headless__option`

Prints the option $3 of the adaptor's own block of the run options $2, or
the default $4 when the block leaves it out.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The option's key
  $4  The default

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The option's key |
| `$4` | The default |

### `agents__headless__state_dir`

Prints the directory runs keep their state under for the run options $2: the
block's state_dir, else .ops/cache/agents/<id> under the project.

args:
  $1  The adaptor's context
  $2  The run options

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |

### `agents__headless__workspace`

Prints the directory the CLI works in for the run options $2: the block's
workspace, else the options' repo when it is a directory on this machine,
else the working directory. A repository URL means nothing to a process that
runs where the checkout already is.

args:
  $1  The adaptor's context
  $2  The run options

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |

### `agents__headless__require_key`

Prints the key the run options $2 carry. Fails, naming the adaptor's
variable, when they carry none: the CLI would stop to ask for a login that
nobody is there to give.

args:
  $1  The adaptor's context
  $2  The run options

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |

### `agents__headless__agent_dir`

Prints the directory of the agent $3 under the run options $2's state.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The agent id |

### `agents__headless__run_dir`

Prints the directory of the run $4 on the agent $3 under the run options
$2's state.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id
  $4  The run id

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The agent id |
| `$4` | The run id |

### `agents__headless__next_run`

Prints the id the next run on the agent $3 takes under the run options $2's
state: run-<n>, one past the runs already there.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The agent id |

### `agents__headless__new_agent`

Makes the state for the agent $3, records the display name $4 in it, and
prints the agent's id, so a listing can name it later.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id
  $4  The agent's display name

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The agent id |
| `$4` | The agent's display name |

### `agents__headless__next_run_id`

Prints the id the next run on the agent directory $1 takes: run-<n>, one
past the runs already there.

  agents__headless__next_run_id /state/chat-1  ->  run-3

## Private functions

- `__agents__headless__require_run_dir`
- `__agents__headless__agent_name`
- `__agents__headless__run_ids`
- `__agents__headless__agent_ids`

