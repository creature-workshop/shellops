# The registry's tools in dependency order -- every tool after the tools it
# needs -- as {order}, or {error} naming the first circular dependency or
# unregistered need the walk meets.
#
# The walk is depth-first from each tool in key order and carries
# {visited, stack, order, error} from one step to the next: a tool already
# visited adds nothing, one still on the stack is a cycle, and any other
# visits what it needs before itself. Once an error is set, every later step
# passes the state through untouched.

# The walk's state before any tool is visited.
def start:
  { visited: {}, stack: {}, order: [], error: null };

# The state with f applied, unless an earlier step already set an error.
def unless_error(f):
  if .error then
    .
  else
    f
  end;

# The state with $tool marked as being walked.
def enter($tool):
  .stack[$tool] = true;

# The state with $tool's walk complete: off the stack, visited, and next in
# the order.
def leave($tool):
  .stack[$tool] = null
  | .visited[$tool] = true
  | .order += [$tool];

# The state failed on meeting $tool again while it is still being walked.
def cycle($tool):
  .error = "Circular dependency detected involving '\($tool)'";

# The state failed on $tool needing a tool the registry does not hold.
def unregistered($tool; $need):
  .error = "Tool '\($tool)' needs '\($need)', which is not registered";

# The walk from $tool: each of its needs walked in turn, then $tool itself.
def visit($registry; $tool):
  # One need of $tool: refused when the registry lacks it, walked otherwise.
  def visit_need($need):
    if ($registry | has($need) | not) then
      unregistered($tool; $need)
    else
      visit($registry; $need)
    end;

  # Every need of $tool, in the order the registry lists them.
  def visit_needs:
    reduce (($registry[$tool].needs // [])[]) as $need (
      .;
      unless_error(visit_need($need))
    );

  if .visited[$tool] then
    .
  elif .stack[$tool] then
    cycle($tool)
  else
    enter($tool)
    | visit_needs
    | unless_error(leave($tool))
  end;

# What the caller reads: the order, or the error that stopped the walk.
def answer:
  if .error then
    { error: .error }
  else
    { order: .order }
  end;

. as $registry
| reduce ($registry | keys[]) as $tool (
    start;
    unless_error(visit($registry; $tool))
  )
| answer
