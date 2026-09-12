# The structs jq module library is one file per concern under this directory:
# array, text, let, merge, flatten. A filter includes the concern it runs,
# `include "array";`, reached through the `-L` search path the structs runner
# and the @jq escape hatch pass. There is no aggregate: jq 1.8 does not carry
# a library's own includes out to the filter that includes it, so a module of
# includes exports only its first. Every library is DEFS-ONLY, as jq requires
# of anything included.
#
# array.jq -- the defs the array verbs run: DEFS-ONLY, included by the
# entrypoints beside the module and by any filter that runs them.
#
# `unique` and `keys` are jq builtins a def of the same name would recurse
# into, so the structs equivalents are `uniq` and `object_keys`.

# Concatenates two arrays slurped into a [a, b] pair: a + b.
def concat: .[0] + .[1];

# Elements of the input array not present in $b.
def difference($b): [.[] | select(. as $l | $b | index($l) | not)];

# Yields each element of an array (or each value of an object).
def each: .[];

# Object as an array of {key, value} entries.
def entries: [to_entries[]];

# First element of an array.
def first: .[0];

# The first defined value of the input array, or $default when it holds
# none. Defined is what the shell's @defined answers: not null, not the
# empty string, not the text null.
def first_defined($default):
  map(select(. != null and . != "" and . != "null"))
  | if length == 0 then
      $default
    else
      .[0]
    end;

# All but the last element of an array.
def init: .[:-1];

# Elements present in both the input array and $b.
def intersect($b): [.[] | select(. as $l | $b | index($l))];

# Last element of an array.
def last: .[-1];

# Length of an array, object (key count), or string.
def len: length;

# Sorted key names of an object (or indices of an array).
def object_keys: keys;

# All but the first element of an array.
def rest: .[1:];

# Sum of numeric array elements; 0 when empty.
def sum: add // 0;

# First $n elements of an array.
def take($n): .[0:$n];

# Array with duplicates removed (sorted, per jq's unique).
def uniq: unique;

# Values of an object (or elements of an array) as an array.
def values: [.[]];
