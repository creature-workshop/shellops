# reaching.jq -- the out-of-tree suites a change selects whole, by
# declaration: a suite whose tests reach outside their process tree runs
# entire when a changed file falls under one of its depends_on areas or a
# nested area of one, and, when it declares none, when any impacted area is
# code rather than inert.
#
#   input:      the effective suites ({<suite>: {reach, depends_on, ...}})
#   $impacted:  the dotted names of the areas the changed files fall under
#   $areas:     the flat area map ({<name>: {inert, ...}})
#
#   ["e2e"]

def out_of_tree:
  to_entries[] | select(.value.reach == "out_of_tree");

# Whether $name is $dep or nested under it.
def under($dep; $name):
  $name == $dep or ($name | startswith($dep + "."));

def depends_hit($deps):
  any($deps[]; . as $dep | any($impacted[]; under($dep; .)));

def any_code_impacted:
  any($impacted[]; ($areas[.].inert // false) | not);

[ out_of_tree
  | (.value.depends_on // []) as $deps
  | select(if $deps == [] then any_code_impacted else depends_hit($deps) end)
  | .key ]
| sort
