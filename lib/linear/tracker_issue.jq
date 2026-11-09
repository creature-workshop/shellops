# What a Linear issue record is as a ticket of the plan, and a workflow state as a state of it: shared by the
# programs that read Linear's answers. A ticket's lane is the name of its project's first initiative, else of its
# project, else null.

def type_of: if .type == "started" and (.name | ascii_downcase | contains("review")) then "in_review" else {backlog: "backlog", unstarted: "todo", started: "in_progress", completed: "done", canceled: "cancelled"}[.type] end;

def state: {name: .name, type: type_of};

def states_of_team: [.states.nodes | sort_by(.position)[] | state];

def lane: (.project.initiatives.nodes[0].name? // .project.name? // null);

def ticket: {
  id: .id,
  key: .identifier,
  title: .title,
  state: (.state | state),
  estimate: .estimate,
  priority: .priority,
  assignee: (.assignee.name? // null),
  milestone: (.projectMilestone.id? // null),
  lane: lane,
  url: .url,
  description: (.description // ""),
  stub: false
};
