# The plan file's document with the ticket $key changed: its state to $state and its milestone to $milestone, each when not empty.

def changed: (if $state != "" then .state = $state else . end) | (if $milestone != "" then .milestone = $milestone else . end);

def tickets: [.tickets[]? | if (.key | tostring) == $key then changed else . end];

.tickets = tickets
