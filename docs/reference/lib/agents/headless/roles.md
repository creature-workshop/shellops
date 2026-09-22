# lib/agents/headless/roles.sh (fragment)

The contract roles that are the same for every headless adaptor: reading a
run, listing agents and runs, ending a run, forgetting an agent, and the
files it produced. An adaptor's own @get_run, @list_agents, @list_runs,
@cancel, @archive and @artifacts each hand their arguments straight to the
call here, so two adaptors never answer the same question two ways.

## Public functions

### `agents__headless__get_run`

Prints the record of the run $4 on the agent $3: its status, what the CLI
wrote as the result, the reviews that output names, the exit code once
recorded and where the output is. Fails when no such run was started.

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

### `agents__headless__list_agents`

Prints the agents the state holds, newest first, as an array of id, status,
latest run id and name; at most the run options' list_limit, one hundred by
default.

args:
  $1  The adaptor's context
  $2  The run options

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |

### `agents__headless__list_runs`

Prints the runs of the agent $3, newest first, as an array of records.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The agent id |

### `agents__headless__cancel`

Ends the run $4 on the agent $3 and marks it cancelled, and prints its id.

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

### `agents__headless__archive`

Forgets the agent $3, its runs' state with it, and prints its id. A run still
going is ended first.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The agent id |

### `agents__headless__artifacts`

Prints the files the agent $3's runs produced, as an array of path and size:
each run's output and errors.

args:
  $1  The adaptor's context
  $2  The run options
  $3  The agent id

| Argument | Meaning |
| --- | --- |
| `$1` | The adaptor's context |
| `$2` | The run options |
| `$3` | The agent id |

## Private functions


