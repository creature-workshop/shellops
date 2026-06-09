# Entrypoint: validate $data against the JSON Schema $schema.
# Args: -n --argjson data <value> --argjson schema <schema>
#
# Emits the first validation error to stderr and exits non-zero when the value
# is invalid; produces no output and exits 0 when it is valid. $schema is passed
# as both the schema to check and the document root so same-document `$ref`
# pointers resolve.
include "jsonschema";
($data | jsonschema_errors($schema; $schema; "$")) as $errors
| if ($errors | length) > 0 then ($errors[0] | halt_error(1)) else empty end
