# Entrypoint: split raw input on $d into a non-empty string array.
# Args: -R -s --arg d <delimiter>
include "text";
split_lines($d)
