# The id of the blocks relation on the issue record that $blocker holds over it, or empty.

def matching: [.inverseRelations.nodes[] | select(.type == "blocks" and .issue.identifier == $blocker) | .id];

(matching | first) // ""
