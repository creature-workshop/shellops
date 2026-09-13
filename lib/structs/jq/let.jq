# let.jq -- the defs behind @let: DEFS-ONLY, included by the let entrypoint
# and by any filter that runs them.

# The shell text of a value: a string as itself, an object or array as
# compact JSON, a number or boolean as its text, null as the empty string.
def let_value:
  if . == null then
    ""
  elif type == "string" then
    .
  elif type == "object" or type == "array" then
    tojson
  else
    tostring
  end;

# The variable name a key binds: its dot-separated segments joined by
# underscores.
#
#     "id"         ->  "id"
#     "state.type" ->  "state_type"
def let_name: gsub("\\."; "_");

# The value a key reaches, walking its segments from the input. A segment
# whose parent is not an object, or that the parent lacks, gives null.
#
# On {"state":{"type":"closed"},"s":"text"}:
#
#     let_at("state.type")  ->  "closed"
#     let_at("state.at")    ->  null      (the object lacks it)
#     let_at("s.type")      ->  null      (a string has no fields)
def let_at($key):
  reduce ($key | split(".")[]) as $segment (
    .;
    if type == "object" then .[$segment] else null end
  );

# One shell assignment per key in $keys, binding $prefix and the key's
# variable name to the value the key reaches, single-quoted for the shell.
# An input that is not an object binds every key to the empty string.
def let_assignments($prefix; $keys):
  . as $doc
  | $keys[]
  | . as $key
  | ($doc | let_at($key)) as $value
  | $prefix + ($key | let_name) + "=" + ($value | let_value | @sh);
