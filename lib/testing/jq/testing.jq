# testing.jq -- the selection commons in jq: pathname arithmetic, the glob
# rules a name or a path matches a suite's patterns by, the file-shaped half of
# discovery, and the area-coverage predicate the resolver and the scorecard
# both ask. Every filter that selects tests reads its shared rules here, so two
# of them cannot answer "does this area cover that file?" differently.
#
# DEFS-ONLY (see lib/structs/jq/array.jq for why a library must be). A
# consumer reaches these by passing this directory to jq as -L and writing
# `include "testing";` in its own filter.
#
# One file rather than one per facet, because jq resolves every file's includes
# against -L instead of inheriting them from the file that included it: a def is
# shared only across an include, and jq 1.8.2 miscompiles a module two includes
# from the consumer -- calls to its own siblings go unlinked and jq aborts.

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

# The paths whose basename matches one of $globs and none of $excludes.
def matching($globs; $excludes):
  map(select(basename | matches_any($globs) and (matches_any($excludes) | not)));

# True when a $PROJ-relative path is eligible for discovery: nothing hidden,
# nothing inside a vendored test-framework lib, and no fixture. A fixture is a
# sample a test feeds to the unit under test, named <module>.fixture.<ext>
# beside that module, so it matches a suite's glob without being a test.
def discoverable:
  (split("/") | any(.[]; startswith(".")) | not)
  and (test("(^|/)lib/bats-[^/]*/") | not)
  and (basename | test("\\.fixture\\.") | not);

def areas_by_path($paths_by_area):
  reduce ($paths_by_area | to_entries[]) as $area ({};
    reduce ($area.value // [])[] as $path (.;
      .[$path] += [$area.key]));

def files_by_area($paths_by_area):
  areas_by_path($paths_by_area) as $by_path
  | reduce .[] as $file ({};
      reduce ($file | ancestors)[] as $ancestor (.;
        reduce ($by_path[$ancestor] // [])[] as $area (.;
          .[$area] += [$file])));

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

# True when any of an area's source paths covers $file.
def area_covers($area; $file):
  $file | covered_by($area.paths);

# The single area whose source path most specifically covers $file -- the
# longest matching path, so a catch-all never shadows a nested one -- as a
# one-element list, or empty when no area's source covers it. The resolver
# selects by this and the scorecard's importers check reads areas by it, so
# the two cannot place a file in different areas.
def source_area($areas; $file):
  [ $areas
    | to_entries[]
    | .key as $area
    | (.value.paths // [])[] as $path
    | select(covers($path; $file))
    | {area: $area, length: ($path | length)}
  ]
  | if length > 0 then [ max_by(.length) | .area ] else [] end;

# An area value's tests as a suite-keyed object (a missing or non-object
# .tests -> {}), the same normalization testing__normalize_tests applies in
# shell. The scorecard's row counts and its dead-entry audit both read
# entries through this, so they cannot disagree on what an area declares.
def normalized_tests:
  if (.tests | type) == "object" then .tests else {} end;

# The source area of each file the edges name, looked up once per file (null
# for a file no area's source covers). The first step of reading the import
# graph (testing__imports__import_edges) at the area level: a file edge becomes an area
# edge through source_area, the most-specific-area rule the resolver selects
# by. The resolver attaches importers' tests by these area edges and widens a
# selection to its importers by them, so the two cannot disagree on who loads
# whom.
def area_of_file($areas; $edges):
  reduce ([ $edges[] | .from, .to ] | unique)[] as $file ({};
    .[$file] = (source_area($areas; $file) | .[0]));

# The distinct importer -> imported area pairs the file edges make; an edge
# whose end no area's source covers, or that stays inside one area, joins
# nothing.
def area_edges($areas; $edges):
  area_of_file($areas; $edges) as $by_file
  | [ $edges[]
      | { from: $by_file[.from], to: $by_file[.to] }
      | select(.from != null and .to != null and .from != .to) ]
  | unique;

# Each area's direct importers: {<area>: [<importer>, ...]}.
def direct_importers($pairs):
  reduce $pairs[] as $edge ({}; .[$edge.to] += [$edge.from]);

# Every area that reaches one of $seen over the importer map, $seen included.
def reach($direct; $seen):
  ([ $seen[] | $direct[.][]? ] | unique) as $next
  | ($next - $seen) as $new
  | if $new == [] then $seen else reach($direct; ($seen + $new | unique)) end;

# The areas whose tests a change to $area must run: its transitive importers.
def importers($direct; $area):
  reach($direct; [$area]) - [$area];
