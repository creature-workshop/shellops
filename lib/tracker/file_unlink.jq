# The plan file's document with $blocker dropped from the blockers of $blocked.

def unlinked: .blocked_by = [(.blocked_by // [])[] | tostring | select(. != $blocker)];

def tickets: [.tickets[]? | if (.key | tostring) == $blocked then unlinked else . end];

.tickets = tickets
