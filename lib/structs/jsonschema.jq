# Entrypoint: validate $data against the JSON Schema $schema.
# Args: -n --argjson data <value> --argjson schema <schema>
#       [--argjson docs <array of {key, value} document entries>]
#
# Emits every validation error to stderr, one per line, and exits non-zero when
# the value is invalid; produces no output and exits 0 when it is valid. $schema
# is both the schema to check and the root document; cross-document `$ref`s
# resolve through the docs entries, keyed by document path relative to the
# schema dir.
include "jsonschema";
(($ARGS.named.docs // []) | from_entries) as $docs
| ($data | jsonschema_errors($schema; $schema; "$"; $docs)) as $errors
| if ($errors | length) > 0 then ($errors | jsonschema_error_report | halt_error(1))
  else empty end
