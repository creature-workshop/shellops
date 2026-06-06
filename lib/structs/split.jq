# Splits raw input on $d into a non-empty string array.
# Args: -R -s --arg d <delimiter>
[rtrimstr("\n") | split($d) | .[] | select(length > 0)]
