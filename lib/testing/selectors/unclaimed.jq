# The changed files no selector that may claim a file claimed.
#
#   input:      the selections ([{id, trust, tests, claimed, unclaimed}])
#   $changed:   the changed files
#   $advisory:  the trust word of a selector whose claims count for nothing

[ .[] | select(.trust != $advisory) | .claimed[] ] as $claimed
| [ $changed[] | select(. as $file | $claimed | index($file) | not) ]
| unique
