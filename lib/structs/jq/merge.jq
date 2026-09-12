# merge.jq -- the def behind @merge and @deepmerge: DEFS-ONLY, included by
# the merge entrypoint and by any filter that runs it.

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
