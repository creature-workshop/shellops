# The plan of a Linear scope, from the team, the project and the issues the API answered with: {scope, team, project, issues}.

include "tracker_issue";

def milestones: [(.project.projectMilestones.nodes // []) | sort_by(.sortOrder)[] | {id, name, target: .targetDate}];

def keys: [.issues[].identifier];

def blocking_out: [.issues[] as $i | $i.relations.nodes[] | select(.type == "blocks") | {blocker: $i.identifier, blocked: .relatedIssue.identifier}];

def blocking_in: [.issues[] as $i | $i.inverseRelations.nodes[] | select(.type == "blocks") | {blocker: .issue.identifier, blocked: $i.identifier}];

def edges: (blocking_out + blocking_in) | unique;

def related: [.issues[] | (.relations.nodes[] | select(.type == "blocks") | .relatedIssue), (.inverseRelations.nodes[] | select(.type == "blocks") | .issue)];

def outside: keys as $k | related | map(select(.identifier as $id | ($k | index($id)) == null)) | unique_by(.identifier);

def stubs: [outside[] | ticket | .stub = true];

def tickets: [.issues[] | ticket] + stubs;

{scope: .scope, states: (.team | states_of_team), milestones: milestones, tickets: tickets, edges: edges}
