# lib/testing/escapes.sh (module)

Would-be escapes: the failing tests a selection would have skipped, whether it
narrowed the run to some tests or found nothing to run at all.

A full-suite failure whose test the record's selection did not include is a
mapping bug -- selection would have gone green while the suite went red. The
comparison is per pipeline and per suite: the record says what each suite's
run was allowed to select and how its runner spells a JUnit classname (its
escape_key), the suite's junit reports say what actually failed, and both come
from the same review's run. A run that ran everything left nothing out and
has no escapes to find.

## Public functions

### `testing__escapes_failed_tests`

The classnames a directory of junit reports marks failed, as a struct array,
deduplicated across reports. A classname reads as the runner wrote it: a test
file for bats, a package with an optional ::binary suffix for nextest. An
absent directory or one holding no reports yields the empty array.

Usage: testing__escapes_failed_tests ".ops/test-reports/unit"

### `testing__escapes_flaky_tests`

The tests a directory of junit reports marks flaky -- failed, then passed on a
retry -- as a struct array of classname::name, deduplicated across reports.
A flaky test passed, so it is never an escape; it is counted so flake shows in
the scorecard rather than as noise in the escape list. An absent directory or
one holding no reports yields the empty array.

Usage: testing__escapes_flaky_tests "engine/target/nextest/tia"

### `testing__escapes_failed_keys`

The join keys a directory of junit reports marks failed, read under one
escape-key strategy: the classnames themselves under file-path, their package
half under package.

  testing__escapes_failed_keys reports/engine package  ->  ["cli","errors"]

  $1 reports directory   $2 escape key (file-path or package)

### `testing__escapes_failed_by_suite`

The failed join keys of every suite the record ran, read out of that suite's
own report directory (<reports>/<suite>) under the escape_key its row names,
as an object keyed by suite. A suite without a report directory has no
failures.

  testing__escapes_failed_by_suite .ops/test-reports "$record"
  -> {"unit": ["test/a.bats"], "engine": ["errors"]}

  $1 reports directory   $2 record

### `testing__escapes_missing_reports`

The suites of a record whose report directory (<reports>/<suite>) holds no
junit report, as a struct array in row order, for a run that narrowed or ran
nothing. A suite selection left out and no report speaks for has no verdict:
its failures are invisible to the join, which must not read that as "no
escapes". A record that ran everything needs no report, so the array is
empty.

  testing__escapes_missing_reports .ops/test-reports "$record"  ->  ["engine"]

  $1 reports directory   $2 record

### `testing__escapes`

The would-be escapes for one run: per suite, the failed keys the row's
selection left out, sorted and deduplicated across suites. A record that did
not narrow has none.

  $1 record   $2 failed keys by suite (object)

Usage: testing__escapes "$record" "$failed"

### `testing__escapes_by_selector`

The failing tests each selector's own answer would have skipped, per
selector on the record: over the file-keyed suite rows, the failed keys the
selector's tests for that suite leave out. A shadow selector is judged by
this before it may leave a test out, and an escape is laid at a tier's
door by it. A record naming no selectors has none to judge.

  testing__escapes_by_selector "$record" '{"unit": ["test/b.bats"]}'
  -> {"areas": [], "trace": ["test/b.bats"]}

  $1 record   $2 failed keys by suite (object)

Usage: testing__escapes_by_selector "$record" "$failed"

### `testing__escapes_own_failures`

A pipeline's failed keys with those already failing on the branch the review
targets left out, per suite. A review stacked on another branch runs that
branch's layers in its full-suite jobs, so their failures show up here too;
they belong to that branch's own review, not this one.

  testing__escapes_own_failures '{"unit":["test/a.bats","test/b.bats"]}' '{"unit":["test/a.bats"]}'
  -> {"unit": ["test/b.bats"]}

  $1 failed keys by suite   $2 the target branch's failed keys by suite

## Private functions

- `__testing__escapes__absorb_suite`
- `__testing__escapes__has_report`

