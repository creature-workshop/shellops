# lib/testing/metrics/schema.sh (fragment)

The record shape, and the two places it is enforced: on write, because a
malformed record is worse than none once the aggregate absorbs it, and on read,
because a record can reach the directory from a CI artifact this code never saw.

## Private functions

- `__testing__metrics__valid`
- `__testing__metrics__read`

