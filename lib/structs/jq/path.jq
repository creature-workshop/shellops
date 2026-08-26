# path.jq -- slash-arithmetic on $PROJ-relative paths, as plain string work.
#
# DEFS-ONLY (see structs.jq for why a library must be): these are the rules
# unrelated consumers answer "what is this file called?" and "is it under that
# path?" by, and they have to agree. They sit beside structs.jq so the `-L`
# search path @jq always passes reaches them: any filter can `include "path"`.
#
# Nothing here knows about areas, suites or tests. testmap.jq layers the area
# rule on top of `covered_by`, and discovery.jq the suite-pattern rule on top
# of `basename`.

# Everything after the last slash.
def basename:
  sub(".*/"; "");

# A basename minus its final extension (lib/string/api.sh -> "api.sh" -> "api";
# an extensionless name is unchanged).
def stem:
  basename | sub("\\.[^.]*$"; "");

# The path itself and every directory above it, root first: lib/string/api.sh
# yields ["lib", "lib/string", "lib/string/api.sh"]. This is `covers` read
# backwards -- every value a path must equal for it to hold of this file -- so
# a consumer holding many files and an index of declared paths can look each
# file up instead of testing every path against every file.
def ancestors:
  split("/") as $parts
  | [ range(1; ($parts | length) + 1) | $parts[0:.] | join("/") ];

# True when $path is $file or a directory prefix of it.
def covers($path; $file):
  $file == $path or ($file | startswith($path + "/"));

# The same rule over a list: true when any of $paths covers the input file.
def covered_by($paths):
  . as $file | any(($paths // [])[]; covers(.; $file));
