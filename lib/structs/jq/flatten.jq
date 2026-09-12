# flatten.jq -- the def behind @flatten: DEFS-ONLY, included by the flatten
# entrypoint and by any filter that runs it.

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
