# Entrypoint: merge $a and $b.
# Args: -n --argjson a --argjson b --argjson opts --arg depth
include "merge";
merge_with($a; $b; $opts; $depth)
