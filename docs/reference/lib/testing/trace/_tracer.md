# lib/testing/trace/_tracer.sh (fragment)

Recording which files a command touches by watching its processes: strace
follows every process the command starts and records every call that names
a file, every connect and every fork. Where the kernel allows a seccomp
filter the other calls are not stopped at all, which keeps the cost near the
untraced run. Private to lib/testing/trace.

## Private functions

- `__testing__trace__permitted`
- `__testing__trace__probe`
- `__testing__trace__runs`
- `__testing__trace__record`
- `__testing__trace__strace`

## Constants and variables

### `__testing__trace__SYSCALLS` (private constant)

The calls the tracer records: every call that takes a filename, the
connects, and the forks that let a child's working directory be placed.

### `__testing__trace__FILTER_FLAG` (private constant)

The flag that filters the untraced calls in the kernel; strace refuses it
where the kernel does.

### `__testing__trace__FLAGS` (private constant)

The tracer flags this host takes, found once per shell: the filter flag
when the kernel allows it, nothing when only a plain trace runs, and the
word none when the host cannot trace. Empty until the first probe.

### `__testing__trace__PROBED` (private constant)

Set once this shell has probed the host, so the probe runs once.

