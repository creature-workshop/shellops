# The tickets of the input that the filter $filter keeps: every one whose state name, state type, milestone and
# assignee equal the filter's, for each field the filter sets.

def unset($field): $filter[$field] == null or $filter[$field] == "";

def keeps: (unset("state") or .state.name == $filter.state)
  and (unset("type") or .state.type == $filter.type)
  and (unset("milestone") or .milestone == $filter.milestone)
  and (unset("assignee") or .assignee == $filter.assignee);

[.[] | select(keeps)]
