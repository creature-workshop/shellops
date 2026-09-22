# lib/testing/metrics/verdict.sh (fragment)

Writing the escape check's verdict into the record of the run it judged.

A run's record is written when the run finishes, before the full suite it is
judged against has, so the record cannot carry the verdict then; the escape
check puts it on afterwards, in place. A record without one has no verdict,
and the rollup counts its run as neither clean nor an escape.

## Public functions

### `testing__metrics__record_verdict`

Puts <escapes> on the record at <file> as its verdict, and each selector's
own escapes beside it when given, and writes the record back. A record that
cannot be read, that the schema rejects with the verdict on it, or that
cannot be written is left as it was, with a warning: the verdict already
reached the review, and a record without it reads as unjudged rather than
wrong.

  testing__metrics__record_verdict .ops/testing-metrics/20260905T221600Z-31234.json '["test/b.bats"]' '{"areas": [], "trace": ["test/b.bats"]}'

args:
  $1  The record file
  $2  The escapes (struct array of join keys), empty for a clean run
  $3  The escapes per selector ({<id>: [keys]}), optional

| Argument | Meaning |
| --- | --- |
| `$1` | The record file |
| `$2` | The escapes (struct array of join keys), empty for a clean run |
| `$3` | The escapes per selector ({<id>: [keys]}), optional |

## Private functions


