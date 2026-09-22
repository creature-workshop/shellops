# lib/testing/metrics/record.sh (fragment)

Assembling a run's record out of its context, its decision, and its suite rows,
and writing it to the metrics directory.

An unwritable directory is logged and the run continues -- measuring a run must
never be able to fail it.

## Public functions

### `testing__metrics__emit`

Writes the run's record and echoes the file it wrote.

  $1 run context   $2 decision   $3 suite rows

Returns 0 even when the record could not be written: the run's own result is
the only thing its exit status is allowed to mean.

Usage: testing__metrics__emit "$run" "$decision" "$rows"

## Private functions

- `__testing__metrics__record`
- `__testing__metrics__run_block`
- `__testing__metrics__context_value`
- `__testing__metrics__selection_block`
- `__testing__metrics__sum_counts`

