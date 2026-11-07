# The id of the team's workflow state named $name, or empty.

([.states.nodes[] | select(.name == $name)] | first | .id) // ""
