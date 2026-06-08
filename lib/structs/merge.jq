# Entrypoint: merge $a and $b.
# Args: -n --argjson a --argjson b --argjson opts --arg depth
include "structs";
merge_with($a; $b; $opts; $depth)
