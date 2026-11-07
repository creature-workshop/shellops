# The plan file's document with the ticket $ticket appended, its empty fields left out.

def entry: $ticket | with_entries(select(.value != "" and .value != null));

def tickets: (.tickets // []) + [entry];

.tickets = tickets
