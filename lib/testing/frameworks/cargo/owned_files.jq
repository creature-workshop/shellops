# The by-area candidate files narrowed to those a cargo package owns.
#
#   input:   {<area>: [<file>, ...]} -- each area's candidate Rust sources.
#   $roots:  [<dir>, ...] -- the directories whose Cargo.toml declares a
#            [package] name.
#
# A package owns a file when one of the file's parent directories is a
# package root. Files no package owns are dropped from their area.

include "testing";

# True when some ancestor directory of the path is a package root. A root of
# "." owns everything, since ancestors never include the repo root itself.
def owned($rootset):
  $rootset["."] == true
  or any(ancestors[]; $rootset[.] == true);

($roots | map({(.): true}) | add // {}) as $rootset
| map_values([ .[] | select(owned($rootset)) ])
