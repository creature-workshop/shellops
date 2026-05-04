# Count publishable workspace members.
# Input: cargo metadata JSON (--no-deps)
# Output: integer

.workspace_members as $members |

[.packages[] | select(.id as $id | $members | index($id))] |
[.[] | select(.publish != false and .publish != ["false"] and .publish != [])] |
length
