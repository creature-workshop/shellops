# Entrypoint: one shell assignment per line binding $prefix + key to the
# value at each positional key of the input object. Args: -r --arg prefix
# <prefix> --args <key>...
include "let";
let_assignments($prefix; $ARGS.positional)
