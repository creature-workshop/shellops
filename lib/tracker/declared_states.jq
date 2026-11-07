# The states of every declared scope as one list, each carrying its tracker's name, from [{scope, states}].

def tagged: .scope.name as $tracker | .states[] | . + {tracker: $tracker};

[.[] | tagged]
