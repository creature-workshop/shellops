# The plan file's document with $blocker recorded among the blockers of $blocked, once.

def blockers: (.blocked_by // []) | map(tostring);

def linked: if (blockers | index($blocker)) then . else .blocked_by = (blockers + [$blocker]) end;

def tickets: [.tickets[]? | if (.key | tostring) == $blocked then linked else . end];

.tickets = tickets
