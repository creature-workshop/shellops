# Union two suite-keyed test maps into one: {<suite>: [files]} merged with another
# {<suite>: [files]}, per suite, de-duplicated.
#
#   input             the first selection map
#   --argjson other   the second selection map

. as $a
| $other as $b
| [ ($a | keys[]), ($b | keys[]) ] | unique
| reduce .[] as $suite ({};
    .[$suite] = (($a[$suite] // []) + ($b[$suite] // []) | unique))
