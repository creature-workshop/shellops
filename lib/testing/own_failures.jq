# own_failures.jq -- a pipeline's failures with those already failing on the
# branch the review targets left out, per suite. A review stacked on another
# branch inherits that branch's failures in its full-suite jobs; they belong
# to that branch's own review, so they are not this review's to answer for.
#
#   input:    {<suite>: [<key>, ...]} -- this pipeline's failed keys
#   $target:  {<suite>: [<key>, ...]} -- the target branch's failed keys
#
#   {"unit": ["test/a.bats", "test/b.bats"]} with $target {"unit": ["test/a.bats"]}
#   ->  {"unit": ["test/b.bats"]}

# One suite's failures without the target's.
def own($keys):
  $keys - ($target[.key] // []);

with_entries(.value = own(.value))
