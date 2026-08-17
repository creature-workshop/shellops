# discovery.jq -- the file-shaped half of test discovery: which paths a suite's
# patterns match, and which paths are eligible to match at all.
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be): the
# derivation pass (derive_all.jq) and the standalone pattern query
# (glob_files.jq) must agree on both, or an area's attached tests and the
# scorecard's orphan check would read the same tree differently.
#
# Reached the same way as testmap.jq: the @jq runner is given `-L <this dir>`,
# so a co-located filter can `include "discovery"`.

# A path's basename -- everything after the last slash.
def basename:
  sub(".*/"; "");

# One character as a regex literal. Alphanumerics stand for themselves;
# everything else is backslash-escaped, which is inert for a character with no
# special meaning and disarms one that has.
def literal_char:
  if test("[A-Za-z0-9]") then . else "\\" + . end;

# Folds one glob character into a partial translation ({re, open}, where `open`
# marks a "[...]" class still being read). Inside a class only a backslash is
# escaped, so ranges and a leading "!" negation keep their meaning.
def glob_char($c; $classes):
  if .open then
    if $c == "]" then { re: (.re + "]"), open: false }
    elif $c == "!" and (.re | endswith("[")) then { re: (.re + "^"), open: true }
    elif $c == "\\" then { re: (.re + "\\\\"), open: true }
    else { re: (.re + $c), open: true }
    end
  elif $c == "*" then { re: (.re + ".*"), open: false }
  elif $c == "?" then { re: (.re + "."), open: false }
  elif $c == "[" and $classes then { re: (.re + "["), open: true }
  else { re: (.re + ($c | literal_char)), open: false }
  end;

# A glob translated to a regex body, with "[...]" read as a character class only
# when $classes is set.
def glob_body($classes):
  reduce (. / "")[] as $c ({ re: "", open: false }; glob_char($c; $classes));

# One shell glob as an anchored regex, matching what fnmatch matches for a name
# with no slash in it: "*", "?", and "[...]" classes. An unterminated "[" is a
# literal, as it is to the shell, so the whole glob is re-read that way.
def glob_regex:
  glob_body(true) as $with_classes
  | (if $with_classes.open then (glob_body(false) | .re) else $with_classes.re end)
  | "^" + . + "$";

# True when the input string matches any of the globs (never, for none).
def matches_any($globs):
  . as $name | any($globs[]; . as $glob | $name | test($glob | glob_regex));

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
