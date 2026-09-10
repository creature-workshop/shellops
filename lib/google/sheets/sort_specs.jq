# The sort specs Google takes, from specs carrying their column index:
# the index, and ASCENDING for asc or DESCENDING for desc, asc unless
# said, in either case. Another order is an error.
def order:
  (.order // "asc") | ascii_downcase
  | if . == "asc" then "ASCENDING"
    elif . == "desc" then "DESCENDING"
    else error("a sort order is asc or desc, not '" + . + "'")
    end;

map({dimensionIndex: .index, sortOrder: order})
