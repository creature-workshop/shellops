# Entrypoint: the next batch of cross-document `$ref` keys to load -- those
# reachable from the root $schema or any loaded document in $docs, minus the
# keys already attempted in $tried.
# Args: -n -c --argjson schema <schema> --argjson docs <map> --argjson tried <array>
include "jsonschema";
$schema | jsonschema_pending_refs($docs; $tried)
