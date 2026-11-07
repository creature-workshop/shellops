# The plan file's document without the ticket $key, and with $key dropped from every ticket's blockers.

def unblocked: if .blocked_by == null then . else .blocked_by = [.blocked_by[] | tostring | select(. != $key)] end;

def tickets: [.tickets[]? | select((.key | tostring) != $key) | unblocked];

.tickets = tickets
