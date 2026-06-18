# Strips $prefix from the front of each path in the input array (paths lacking it
# pass through). Used to make absolute find output $PROJ-relative in one pass,
# rather than a jq fork per file.
map(ltrimstr($prefix))
