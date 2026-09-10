# The query object as a URL query string: one key=value pair per field, the
# value percent-encoded, pairs joined with &.
#
#   {"q":"name = 'a'","fields":"id,name"}  ->  q=name%20%3D%20%27a%27&fields=id%2Cname

# One key=value pair, its value percent-encoded. jq 1.6's @uri leaves an
# apostrophe alone, so encode it here and a Drive q= reads the same on 1.6
# as on 1.7.
def pair:
  "\(.key)=\(.value | tostring | @uri | gsub("'"; "%27"))";

to_entries
| map(pair)
| join("&")
