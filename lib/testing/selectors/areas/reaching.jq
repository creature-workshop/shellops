# reaching.jq -- the out-of-tree suites a change selects whole, by
# declaration: one with a depends_on area a changed file falls under, or a
# nested area of one; and one declaring none, when any impacted area is code
# rather than inert.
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

# The reached suites' names, sorted.
def reaching:
  [ out_of_tree
    | (.value.depends_on // []) as $deps
    | select(if $deps == [] then any_code_impacted else depends_hit($deps) end)
    | .key ]
  | sort;

reaching
