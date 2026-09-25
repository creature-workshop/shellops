# lib/testing/trace/map.sh (fragment)

The trace map: every test of every file-keyed suite run one file at a time
under the tracer, and what each one touched, as one struct keyed by the
commit it ran at. Each test file runs in a fresh process the caller names
(ops test suite <name> <file>, for the CLI), and only that process's
descendants count, so what it loads to start is not the test's dependency.

The map is kept after every file, so a run cut short leaves the map it
had; and a run starts from the map it is given, carrying forward every
entry whose files are unchanged since the commit it was traced at, so the
next run traces only the rest.

  testing__trace__map   the map for a set of suites, every test run traced

## Public functions

### `testing__trace__map`

Records the map for the effective <suites>: every test file of every
traceable suite (one whose runner joins escapes by file path, with a root
to enumerate under) run on its own under the tracer by the given command,
except the files <prior> holds an entry for that still holds: one naming
the commit it was traced at, none of whose files, the test file among
them, differ between that commit and this run's. A run recording no commit
carries nothing forward. The map is kept, as file and note, after every
file traced, so a run cut short leaves the map it had. Fails when the host
cannot trace; stops, keeping what it has, when a test's run ends by a
signal, since what that test read is incomplete. A failing test still
records what it read, with its status.

  testing__trace__map "$suites" "$prior" "$SHELLOPS_DIR/cli/test" suite
  ->  {"commit": "9fa43442...", "recorded_at": "2026-09-18T20:00:00Z",
       "tracer": "strace", "suites": {"unit": {"runner": "bats", "tests": {
         "test/string.api.bats": {"commit": "9fa43442...", "status": "passed",
                                  "reads": [...], ...}}}}}

args:
  $1  The effective suites (from testing__effective_suites)
  $2  The map to start from (from testing__trace__latest_map), or empty
  $@  The command that runs one file of a suite, given the suite name and
      the file as its last two arguments

| Argument | Meaning |
| --- | --- |
| `$1` | The effective suites (from testing__effective_suites) |
| `$2` | The map to start from (from testing__trace__latest_map), or empty |
| `$@` | The command that runs one file of a suite, given the suite name and the file as its last two arguments |

## Private functions

- `__testing__trace__map__commit`
- `__testing__trace__map__suite`
- `__testing__trace__map__traceable`
- `__testing__trace__map__files`
- `__testing__trace__map__plan`
- `__testing__trace__map__diffs`
- `__testing__trace__map__diff`
- `__testing__trace__map__trace_each`
- `__testing__trace__map__test`
- `__testing__trace__map__entry`
- `__testing__trace__map__status`
- `__testing__trace__map__run`

## Constants and variables

### `__testing__trace__map__STATUS` (private constant)

How one test file's run under the tracer ended: the words an entry's status
carries, the schema's status set.

### `__testing__trace__map__PLAN` (private constant)

The program that plans a run from the prior map: which entries carry
forward, and which files are left to trace.

