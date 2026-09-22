# lib/testing/metrics/collect.sh (fragment)

Collecting the records other pipelines wrote into this one's metrics directory,
so a rollup read here spans the reviews merged before it rather than this run
alone.

A record outlives its run only as the artifacts archive of a job that kept
it. Each review merged into a branch left one on its latest pipeline: the
job that ran the impacted selection wrote it, and the escape check put its
verdict on it and kept that copy. This reads the archives back, the judged
copy first, and puts the records beside whatever the directory already holds.

A review whose record the directory already holds is not read again: a
review merges only once its pipeline has finished, so the archive its record
came from never changes. A directory carried from one pipeline to the next
therefore costs each pipeline only the reviews merged since.

## Public functions

### `testing__metrics__collect`

Copies into the metrics directory the records the reviews merged into <branch>
at or after <since> left in their pipelines' archives, and prints the tally
as {reviews, records, held, skipped}: how many merged reviews it looked at,
how many records it collected, how many reviews the directory already held a
record of, and how many reviews it read no record from.

A review it reads no record from -- a pipeline the forge no longer answers
for, an impacted job that kept no archive, an archive with no record in it --
is a gap in the evidence rather than a failure of the collection: it is named
in a warning, counted as skipped, and left out. The list of merged reviews
failing to load is a failure.

  testing__metrics__collect "$options" "2026-08-15T00:00:00Z" main
  ->  {"reviews": 41, "records": 5, "held": 34, "skipped": 2}

args:
  $1  Forge options (.token; owner/repo optional)
  $2  ISO-8601 timestamp; only reviews merged at or after it are read
  $3  The branch the reviews were merged into

| Argument | Meaning |
| --- | --- |
| `$1` | Forge options (.token; owner/repo optional) |
| `$2` | ISO-8601 timestamp; only reviews merged at or after it are read |
| `$3` | The branch the reviews were merged into |

## Private functions

- `__testing__metrics__collect__held_reviews`
- `__testing__metrics__collect__note_review`
- `__testing__metrics__collect__absorb_review`
- `__testing__metrics__collect__is_review`
- `__testing__metrics__collect__add`
- `__testing__metrics__collect__review_records`
- `__testing__metrics__collect__record_job`
- `__testing__metrics__collect__archived_job`
- `__testing__metrics__collect__is_job`
- `__testing__metrics__collect__copy_records`
- `__testing__metrics__collect__copy_record`

## Constants and variables

### `__testing__metrics__collect__VERDICT_JOB` (private constant)

The job whose archived copy of the metrics record carries the verdict, the
escape check, under whatever prefix the pipeline gives its jobs.

### `__testing__metrics__collect__RUN_JOB` (private constant)

The job whose copy is read when the check kept none: the selection run.

