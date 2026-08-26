# structs.jq -- the importable jq module library for the structs backend.
#
# DEFS-ONLY: this file contains only `def` definitions and no trailing top-level
# program expression. jq requires an `include`d library to be defs-only -- a
# module with a main expression fails to compile with "library should only have
# function definitions, not a main expression".
#
# How it is reached: the structs runner (__structs__filter) and the @jq escape
# hatch invoke jq with `-L <this dir>`, so backend program files and external
# filters alike can `include "structs"; <def>`. The `-L` search-path flag is the
# reliable import mechanism on jq 1.8; relative `include "x" {search:"$ORIGIN"}`
# is broken there, so it is deliberately not used.
#
# Single source of truth: every structs verb's backend logic lives here as a
# named def. The co-located <verb>.jq files are thin entrypoints that include
# this module and call the matching def; consumers in other lib modules import
# the same defs the same way.
#
# Builtin-shadowing note: `unique` and `keys` are jq builtins that a def of the
# same name would recurse into, so the structs equivalents are named `uniq` and
# `object_keys`. The remaining names are unambiguous.

include "jsonschema";

# Concatenates two arrays slurped into a [a, b] pair: a + b.
def concat: .[0] + .[1];

# Elements of the input array not present in $b.
def difference($b): [.[] | select(. as $l | $b | index($l) | not)];

# Yields each element of an array (or each value of an object).
def each: .[];

# Emits $v unchanged -- with `-n --arg v`, encodes a bash string as a JSON
# string value.
def encode_string($v): $v;

# Object as an array of {key, value} entries.
def entries: [to_entries[]];

# First element of an array.
def first: .[0];

# Flattens a nested tree -- an object of name -> node where a node may nest a
# child tree under $child_key -- into a flat object keyed by the $sep-joined path
# from the root (e.g. "lib", "lib.areas", "engine.ast"). Each value is its node
# with $child_key removed. Parent entries precede their descendants. The caller
# owns any inheritance/transform: the dotted keys carry the ancestry to resolve.
def flatten($child_key; $sep):
  def go($prefix):
    [ to_entries[]
      | (if $prefix == "" then .key else $prefix + $sep + .key end) as $dotted
      | { ($dotted): (.value | del(.[$child_key])) },
        (.value[$child_key] // {} | go($dotted))
    ] | add // {};
  go("");

# Parses JSON from text that may be wrapped in a markdown code fence: trims
# whitespace, tries fromjson, then strips one fence (``` or ```lang ...) and
# parses the inner body. Input is read raw (-Rs); output is JSON.
def from_codeblock:
  def trim: gsub("^\\s+"; "") | gsub("\\s+$"; "");
  def strip_fence:
    trim
    | if test("^```") then
        sub("^```[A-Za-z0-9]*[[:space:]]*\n"; "")
        | sub("\n[[:space:]]*```[[:space:]]*$"; "")
      else . end
    | trim;
  . as $raw
  | try ($raw | trim | fromjson) catch ($raw | strip_fence | fromjson);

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

# All but the last element of an array.
def init: .[:-1];

# Elements present in both the input array and $b.
def intersect($b): [.[] | select(. as $l | $b | index($l))];

# Emits true; under `jq -e` this yields exit 0 only for valid parseable input.
def is_valid: true;

# Length of an array, object (key count), or string.
def len: length;

# Last element of an array.
def last: .[-1];

# True when the input string matches any of the globs (never, for none).
def matches_any($globs):
  . as $name | any($globs[]; . as $glob | $name | test($glob | glob_regex));

# Merges $a and $b.
#
# $depth selects the shape:
#   "shallow"  only top-level keys are merged (object values from $b replace).
#   "deep"     nested objects merge recursively (jq's `*` when arrays replace).
#
# $opts.arrays selects how two arrays at the same key combine:
#   "replace"  (default) $b wins, matching `+` / `*`.
#   "concat"   $a ++ $b, keeping duplicates and order.
#   "union"    $a ++ $b de-duplicated and sorted (like uniq).
#
# With the defaults (depth from the verb, opts {}) this reproduces `$a + $b`
# for shallow and `$a * $b` for deep, so existing callers are unaffected.
def merge_with($a; $b; $opts; $depth):
  def combine($x; $y):
    if ($x | type) == "array" and ($y | type) == "array" then
      ($opts.arrays // "replace") as $strategy
      | if $strategy == "union" then ($x + $y | unique)
        elif $strategy == "concat" then ($x + $y)
        else $y end
    elif $depth == "deep" and ($x | type) == "object" and ($y | type) == "object" then
      reduce ($y | keys_unsorted[]) as $k ($x;
        .[$k] = (if ($x | has($k)) then combine($x[$k]; $y[$k]) else $y[$k] end))
    else
      $y
    end;
  reduce ($b | keys_unsorted[]) as $k ($a;
    .[$k] = (if ($a | has($k)) then combine($a[$k]; $b[$k]) else $b[$k] end));

# Sorted key names of an object (or indices of an array).
def object_keys: keys;

# All but the first element of an array.
def rest: .[1:];

# Coerces a value to a single scalar string: arrays -> first element,
# strings -> as-is, null/missing -> "", anything else -> stringified.
def scalar:
  if type == "array" then .[0] // ""
  elif type == "string" then .
  elif . == null then ""
  else tostring
  end;

# Splits raw input on $d into a non-empty string array.
def split_lines($d): [rtrimstr("\n") | split($d) | .[] | select(length > 0)];

# Sum of numeric array elements; 0 when empty.
def sum: add // 0;

# First $n elements of an array.
def take($n): .[0:$n];

# Array with duplicates removed (sorted, per jq's unique).
def uniq: unique;

# Decodes a value to raw text. $opts.compact (default false): when true,
# structured values (objects, arrays) render as compact single-line JSON;
# strings are always verbatim and scalars (number/boolean/null) are identical
# in both modes, so the default reproduces `jq -r '.'`.
def unwrap($opts):
  if ($opts.compact // false) and type != "string" then tojson else . end;

# Values of an object (or elements of an array) as an array.
def values: [.[]];
