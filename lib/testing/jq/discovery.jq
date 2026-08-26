# discovery.jq -- the file-shaped half of test discovery: which paths a suite's
# patterns match, and which paths are eligible to match at all.
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be): the
# derivation pass (derive_all.jq) and the standalone pattern query
# (glob_files.jq) must agree on both, or an area's attached tests and the
# scorecard's orphan check would read the same tree differently.
#
# Reached the same way as testmap.jq: the @jq runner is given `-L <this dir>`,
# so a co-located filter can `include "discovery"`. Glob matching itself is not
# ours -- `matches_any` and the glob-to-regex translation behind it are structs
# defs, on the search path @jq always passes.

include "structs";

# A path's basename -- everything after the last slash.
def basename:
  sub(".*/"; "");

# The paths whose basename matches one of $globs and none of $excludes.
def matching($globs; $excludes):
  map(select(basename | matches_any($globs) and (matches_any($excludes) | not)));

# True when a $PROJ-relative path is eligible for discovery: nothing hidden, and
# nothing inside a vendored test-framework lib.
def discoverable:
  (split("/") | any(.[]; startswith(".")) | not)
  and (test("(^|/)lib/bats-[^/]*/") | not);

# A source file's stem: its basename minus the final extension
# (lib/string/api.sh -> api).
def source_stem:
  basename | sub("\\.[^.]*$"; "");

# A test file's stem: its basename minus the first glob suffix it ends with,
# where a glob's suffix is the pattern minus its leading "*" (string.api.bats
# with *.bats -> string.api).
def candidate_stem($suffixes):
  basename as $b
  | ([$suffixes[] | select(. as $s | $b | endswith($s))][0] // "") as $suf
  | $b | rtrimstr($suf);

# The literal suffixes a suite's globs end with, for candidate_stem.
def glob_suffixes:
  map(sub("^\\*"; ""));
