# lib/forks/api.sh (module)

Counting the forks and program starts one command costs.

Every shellops command is fork-bound: forks and execs account for nearly all
of its wall time, so the number a change is judged by is how many it makes.
forks__trace records a command under strace, the report functions read the
trace back, and forks.profile.op.sh offers both as the forks profiler.

## Public functions

### `forks__trace`

Runs a command under strace, following every child, and writes the trace to
$1. Only clone, clone3 and execve are recorded. The command's stdout is
dropped and its stderr passes through; forks__trace returns the command's
own status so a failing command is not mistaken for a cheap one.

args:
  $1  The file to write the trace to
  $@  The command and its arguments

| Argument | Meaning |
| --- | --- |
| `$1` | The file to write the trace to |
| `$@` | The command and its arguments |

### `forks__totals`

The fork and program-start totals of the trace at $1, as a struct object.

  forks__totals trace.txt  ->  {"forks":2506,"starts":684}

### `forks__by_program`

How many times each program started in the trace at $1 and its share of
every start in percent, as a struct array, most started first.

  forks__by_program trace.txt  ->  [{"program":"jq","starts":478,"share":69.9}, ...]

### `forks__table`

The trace at $1 as a table: each program with its starts and share, then
the totals under a rule. Named apart from the profile roles on purpose: the
forks profiler's @report re-homes to forks_report, and a library function of
that name would be replaced by the role that calls it.

  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   Program                       Starts       Share
  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   jq                               478       69.9%
   grep                             113       16.5%
  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   Programs started                 684
   Forks                           2506
  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

## Private functions

- `__forks__awk`
- `__forks__program_row`
- `__forks__total_rows`

