#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'FRAGMENT'
The record shape, and the two places it is enforced: on write, because a
malformed record is worse than none once the aggregate absorbs it, and on read,
because a record can reach the directory from a CI artifact this code never saw.
FRAGMENT

__testing_metrics__SCHEMA="$SHELLOPS_DIR/schema/testing-metrics.schema.json"

:<<'DOC'
Prints true when <record> satisfies the record schema, false when it does not.
The validator's own errors go to stderr either way.

  $1 record
DOC
__testing_metrics__valid() {
  @succeeds @validate "$1" "$__testing_metrics__SCHEMA"
}

:<<'DOC'
Prints the record at <path>, and returns non-zero without printing when the file
does not parse or the schema rejects it.

  $1 path
DOC
__testing_metrics__read() {
  @load "$1" "$__testing_metrics__SCHEMA" 2>/dev/null
}
