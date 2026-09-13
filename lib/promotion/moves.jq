# The branches at a site that a tag at $rung moves: every branch there naming
# a rung at or below it, in the order the site lists them. The input is the
# site's row, branch to the rung it names.
# Args: --argjson rungs <rungs, lowest first> --arg rung <rung>

# Where $name sits on the ladder, the lowest rung at 0; a rung the ladder
# lacks is an error, since a row naming one is a ladder's mistake.
def rank($name):
  ($rungs | index($name))
  // error("the ladder has no rung '\($name)'");

# Whether a tag at $rung reaches the rung the input entry's branch names.
def reached:
  rank(.value) <= rank($rung);

[ to_entries[] | select(reached) | .key ]
