# lib/testing/scorecard/gate.sh (module)

The scorecard's verdict, and the exit status a CI job carries it as.

  testing__scorecard__verdict      clean, blocked or advisory, for a report
  testing__scorecard__exit_status  the status a job exits with for a verdict

## Public functions

### `testing__scorecard__verdict`

Logs and prints the verdict for a report: clean when the mapping is complete
or the repo has no testing config, blocked when the mapping is incomplete,
advisory when it is complete but carries findings that cost time and not
safety (undeclared directories), or that the trace map names and the
mapping has not yet answered for (trace gaps, reach gaps). A report missing the blocks the verdict is
counted from is blocked: a check that never answered leaves zero gaps behind,
and passing on that is a gate reporting perfect health it did not measure.

  testing__scorecard__verdict "$report"  ->  advisory

  $1  The scorecard report (from testing__scorecard__scorecard)

### `testing__scorecard__exit_status`

The exit status a CI job carries a verdict as: 0 for clean, 1 for blocked so
the job fails, 2 for advisory so a job mapping that code to allow_failure
shows passed with warnings. The one place a verdict becomes a number, at the
boundary where a job can carry nothing else.

  testing__scorecard__exit_status advisory  ->  2

  $1  The verdict

## Private functions


