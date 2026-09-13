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

# One shell assignment per key in $keys, binding $prefix + key to the
# input object's value there, single-quoted for the shell. An input that
# is not an object binds every key to the empty string.
def let_assignments($prefix; $keys):
  . as $doc
  | $keys[]
  | . as $key
  | ($doc | if type == "object" then .[$key] else null end) as $value
  | $prefix + $key + "=" + ($value | let_value | @sh);
