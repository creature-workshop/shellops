# importers_of.jq -- the named areas together with every area that loads one
# of them, however many hops away, so a selection scoped to the named areas
# can still carry the tests of what depends on them.
#
# Input: the flat {<dotted-name>: <area>} map (from areas__compute_areas), every
#        area, so importers outside the named set are seen.
# Args:  --argjson edges [{from, to}, ...]  the import graph over the tracked
#                                          files (testing__imports__import_edges)
#        --argjson names [<dotted-name>, ...]  the areas to start from
#
#   importers_of  ->  ["lib.alpha", "lib.beta"]   (lib.alpha loads lib.beta)

include "testing";

direct_importers(area_edges(.; $edges)) as $direct
| reach($direct; $names)
| sort
