# path.jq -- pathname arithmetic, and the glob patterns that match a pathname
# component, as plain string work.
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be): these
# are the rules unrelated consumers answer "what is this file called?", "is it
# under that path?" and "does this name match that pattern?" by, and they have
# to agree.
#
# Nothing here knows about areas, suites or tests. testmap.jq layers the area
# rule on top of `covered_by`, and discovery.jq the suite-pattern rule on top
# of `basename` and `matches_any`.
#
# A consumer reaches these by passing this directory to jq as -L and writing
# `include "path";` in its own filter.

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

# One shell glob as an anchored regex, matching what fnmatch matches for a name
# with no slash in it: "*", "?", and "[...]" classes.
#
# The translation is a left fold over the glob's characters carrying
# {re, open}: the regex so far, and whether a "[...]" class is still open. Which
# of the two character rules below applies is exactly that `open` flag.
def glob_regex:

  # One character as itself. Alphanumerics already stand for themselves;
  # everything else is backslash-escaped, which is inert for a character with no
  # regex meaning and disarms one that has.
  def quoted($c):
    if $c | test("[A-Za-z0-9]") then $c else "\\" + $c end;

  # Inside "[...]": only the backslash is escaped, so ranges keep their meaning
  # and a leading "!" becomes the regex negation.
  def in_class($c):
    if $c == "]" then { re: (.re + "]"), open: false }
    elif $c == "!" and (.re | endswith("[")) then { re: (.re + "^"), open: true }
    elif $c == "\\" then { re: (.re + "\\\\"), open: true }
    else { re: (.re + $c), open: true }
    end;

  # Outside one: the two wildcards, and "[" opening a class when $classes says
  # to read it as one.
  def in_pattern($c; $classes):
    if $c == "*" then { re: (.re + ".*"), open: false }
    elif $c == "?" then { re: (.re + "."), open: false }
    elif $c == "[" and $classes then { re: (.re + "["), open: true }
    else { re: (.re + quoted($c)), open: false }
    end;

  def translate($classes):
    reduce (. / "")[] as $c ({ re: "", open: false };
      if .open then in_class($c) else in_pattern($c; $classes) end);

  # A "[" the glob never closes is a literal to the shell, so a translation
  # that ends mid-class is discarded and the glob re-read with classes off.
  translate(true) as $classed
  | (if $classed.open then (translate(false) | .re) else $classed.re end)
  | "^" + . + "$";

# True when the input string matches any of the globs (never, for none).
def matches_any($globs):
  . as $name | any($globs[]; . as $glob | $name | test($glob | glob_regex));

# True when a word contains a glob metacharacter -- the shell's rule for
# whether it is a pattern at all rather than a literal name.
def has_glob_chars:
  test("[*?\\[]");

# A whole path against a whole path-glob, the way the shell expands one:
# component by component, so "*" and "?" never cross a "/". The component
# counts must agree -- a two-segment glob never matches a three-segment path.
def matches_path_glob($glob):
  split("/") as $parts
  | ($glob | split("/")) as $globs
  | ($parts | length) == ($globs | length)
    and all(range($globs | length);
        . as $i | $parts[$i] | test($globs[$i] | glob_regex));
