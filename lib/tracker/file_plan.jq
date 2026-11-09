# The plan a plan file keeps, as the tracker kind's plan struct, for the scope $scope, whose states are $states and
# whose default state is $default. A ticket naming a state the file does not have fails the read, naming it.

def text: if . == null then null else tostring end;

def names: $states | map(.name) | join(", ");

def state_named($name): ($states | map(select(.name == $name)) | first) // error("no state named \($name) in the plan file; its states: \(names)");

def state: if .state == null then $default else (.state | tostring | state_named(.)) end;

def milestone: {id: (.id | tostring), name: ((.name // .id) | tostring), target: (.target | text)};

def ticket: {
  id: (.key | tostring),
  key: (.key | tostring),
  title: ((.title // "") | tostring),
  state: state,
  estimate: .estimate,
  priority: .priority,
  assignee: (.assignee | text),
  milestone: (.milestone | text),
  lane: (.lane | text),
  url: null,
  description: ((.description // "") | tostring),
  stub: false
};

def milestones: [.milestones[]? | milestone];

def tickets: [.tickets[]? | ticket];

def edges: [.tickets[]? as $t | ($t.blocked_by // [])[] | {blocker: tostring, blocked: ($t.key | tostring)}];

{scope: $scope, states: $states, milestones: milestones, tickets: tickets, edges: edges}
