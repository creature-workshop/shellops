# Elements of the input array not present in $b. Args: --argjson b <array>
[.[] | select(. as $l | $b | index($l) | not)]
