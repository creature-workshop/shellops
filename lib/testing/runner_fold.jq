# One strategy's batch-derived files folded into the runner-derived map.
#
#   input:     the map so far -- {<area>: {<suite>: [<file>, ...]}}.
#   $suite:    the suite the files were derived for.
#   $derived:  {<area>: [<file>, ...]} -- what the runner's batch discovery
#              answered.
#
# Each area's files land under its $suite key, merged with whatever an
# earlier strategy already put there. An area whose list is empty adds
# nothing.

reduce ($derived | to_entries[]) as $area (.;
  if ($area.value | length) == 0 then .
  else .[$area.key][$suite] = ((.[$area.key][$suite] // []) + $area.value | unique)
  end)
