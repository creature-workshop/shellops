# A flat file list handed to each area whose paths cover it.
#
#   input:   [<file>, ...] -- $PROJ-relative paths, e.g. the test files a
#            framework's own enumeration reports.
#   $areas:  {<area>: [<path>, ...]} -- each area's declared paths.
#
# A file lands in every area whose paths cover it; a file under no area's
# paths is dropped. This is the area-keying half of the "native" discovery
# strategy -- the framework answers "what are the test files?", this answers
# "whose are they?".

include "testing";

. as $files
| $areas
| map_values(. as $paths | [ $files[] | select(covered_by($paths)) ] | unique)
