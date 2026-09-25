# The marks the landing queue reads off a merge request's labels: which of the
# queue's own states the labels are showing, and the priority a person set.
#
# The state is a view the tick rendered and never an input (ADR.2@scheduler);
# it is read here only so a tick that finds the label already right writes
# nothing. The priority is the other way round, a mark a person sets and the
# tick obeys (ADR.19@global), scored by the table the queue was given, with a
# merge request carrying none scored 0 so a label can put one below it.
#
# Input:  {labels, states, priorities}, the states ordered as the queue has
#         them, the priorities a label-to-score table
# Output: {label, priority}
#
#   {"labels":["type/fix","priority/urgent","scheduler/next-merge"],
#    "states":["scheduler/reviewing","scheduler/awaiting-merge","scheduler/next-merge"],
#    "priorities":{"priority/low":-1,"priority/high":1,"priority/urgent":2}}
#     ->  {"label":"scheduler/next-merge","priority":2}

# The state the labels show, and nothing when they show none. A merge request
# somehow carrying two is read at the one the queue holds first, so the tick
# renders the state it decided and the other comes off with it.
def state($labels; $states):
  [ $states[] | select(. as $state | $labels | index($state)) ]
  | first
  // "";

# The highest score the labels carry, and 0 when they carry none, which is
# above a label scored below it and below every label scored above.
def priority($labels; $priorities):
  [ $labels[] | $priorities[.] | select(. != null) ]
  | max
  // 0;

. as $in
| ($in.labels // []) as $labels
| { label: state($labels; $in.states), priority: priority($labels; $in.priorities) }
