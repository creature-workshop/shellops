# lib/testing/metrics/fixtures.sh (fragment)

Test fixtures for the metrics module: records built the way the module builds
them, for suites that need records on disk without caring how they got there.

Fixtures sit beside the API rather than inside it, so importing the module for
production use does not also import them. Each takes the directory it builds
into as an argument and touches nothing else.

## Public functions

### `testing__metrics__fixture_record`

Writes one record through the module's own emit path, from a controlled
decision with one suite row whose duration is the one given: the row is built
the way the module builds it, then its measured duration is replaced, since
the module reads the clock twice and a second boundary between the reads
would make the value drift. Every field a caller asserts on is an argument,
so no case depends on wall-clock timing.

  $1 dir  $2 mode  $3 reason  $4 selected  $5 total  $6 duration  $7 status

### `testing__metrics__fixture_staged_record`

Places a hand-written record in <dir> directly, for callers exercising reading
and aggregation rather than writing: the run duration is what the rollup
measures against, and only a hand-written record can state one.

  $1 dir  $2 name  $3 mode  $4 reason  $5 selected  $6 total  $7 run seconds
  $8 status (default passed)

### `testing__metrics__fixture_verdict`

Puts the escape check's verdict on a staged record, through the module's own
verdict path.

  $1 dir  $2 name  $3 escapes (struct array), empty for a clean run

## Private functions


