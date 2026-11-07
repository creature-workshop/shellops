# The key the next ticket of the document takes: $prefix, a dash, and one past the highest number a key of that prefix carries.

def numbers: [.tickets[]? | .key | tostring | select(startswith($prefix + "-")) | split("-") | last | tonumber? // 0];

def highest: numbers | max // 0;

"\($prefix)-\(highest + 1)"
