# List publishable workspace member names.
# Input: cargo metadata JSON (--no-deps)
# Output: JSON array of package names, e.g. ["blizz", "blizz-derive"]

.workspace_members as $members |
[.packages[] | select(.id as $id | $members | index($id))] |
[.[] | select(.publish != false and .publish != ["false"] and .publish != [])] |
[.[].name]
