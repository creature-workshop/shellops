# Entrypoint: emits true; under `jq -e` yields exit 0 only for valid input.
include "structs";
is_valid
