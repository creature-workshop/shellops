# The query object as a URL query string: one key=value pair per field, the
# value percent-encoded, pairs joined with &. An array value repeats its
# key once per element, the way a server reads a parameter given several
# times.
#
#   {"q":"name = 'a'","fields":"id,name"}  ->  q=name%20%3D%20%27a%27&fields=id%2Cname
#   {"ranges":["A1","B2"]}                  ->  ranges=A1&ranges=B2
include "uri";

# A value percent-encoded, a number or a boolean by its text.
def encoded:
  tostring | uri_component;

# One key=value pair.
def pair($key; $value):
  "\($key)=\($value | encoded)";

# The pairs one field yields: one per element of an array, else one.
def pairs:
  if (.value | type) == "array" then
    .key as $key | [.value[] | pair($key; .)]
  else
    [pair(.key; .value)]
  end;

to_entries
| map(pairs)
| add // []
| join("&")
