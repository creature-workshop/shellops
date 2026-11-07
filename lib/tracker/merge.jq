# The plan of the whole repository from the plans of every declared scope: {scopes, plans}.
# Each state, milestone and ticket carries its tracker's name; the edges each tracker records are joined by the ones a
# ticket's description writes as "Blocked by <key>" or "Blocks <key>", a key naming its tracker with a colon when
# it must. A key is PREFIX-12, org/repo#12 or #12, and the line's references end at the first word that is not
# one. A stub that another declared tracker holds as a ticket is dropped, and one no tracker holds is kept.

def named(plan): plan.scope.name;

def tickets: [.plans[] | named(.) as $t | .tickets[] | . + {tracker: $t}];

def states: [.plans[] | named(.) as $t | .states[] | . + {tracker: $t}];

def milestones: [.plans[] | named(.) as $t | .milestones[] | . + {tracker: $t}];

def recorded: [.plans[] | .edges[]];

def bare_key: sub("^[A-Za-z0-9_-]+:"; "") | sub("[.,;:]+$"; "");

def is_key: test("^([A-Za-z][A-Za-z0-9_]*-[0-9]+|[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[0-9]+|#[0-9]+)$");

def leading_keys: if length == 0 or ((.[0] | is_key) | not) then [] else [.[0]] + (.[1:] | leading_keys) end;

def references(line): [line | scan("[^ ,;]+") | bare_key] | leading_keys;

def prose_edges_of($ticket):
  [$ticket.description // "" | scan("(?i)blocked by:? *([^\n]+)") | .[0] | references(.)[] | {blocker: ., blocked: $ticket.key}]
  + [$ticket.description // "" | scan("(?i)blocks:? *([^\n]+)") | .[0] | references(.)[] | {blocker: $ticket.key, blocked: .}];

def prose: [tickets[] | select(.stub | not) | prose_edges_of(.)[]];

def edges: (recorded + prose) | unique;

def held: [tickets[] | select(.stub | not) | .key];

def resolved: held as $h | [tickets[] | .key as $key | select((.stub | not) or (($h | index($key)) == null))] | unique_by(.key);

def referenced: [edges[] | (.blocker, .blocked)] | unique;

def unknown: (resolved | map(.key)) as $k | [referenced[] | . as $key | select(($k | index($key)) == null)];

def stub_for(key): {id: key, key: key, title: key, state: {name: "todo", type: "todo"}, estimate: null, priority: null, assignee: null, milestone: null, url: null, description: "", stub: true, tracker: null};

def with_stubs: resolved + [unknown[] | stub_for(.)];

{scopes: .scopes, states: states, milestones: milestones, tickets: with_stubs, edges: edges}
