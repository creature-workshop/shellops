# Elements present in both the input array and $b. Args: --argjson b <array>
[.[] | select(. as $l | $b | index($l))]
