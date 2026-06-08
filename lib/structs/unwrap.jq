# Entrypoint: decode a value to raw text; compact JSON for structured values
# when $opts.compact is true, strings always verbatim.
# Args: -r --argjson opts <options>
include "structs";
unwrap($opts)
