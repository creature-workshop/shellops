# The query object as a URL query string: one key=value pair per field, the
# value percent-encoded, pairs joined with &.
#
#   {"q":"name = 'a'","fields":"id,name"}  ->  q=name%20%3D%20%27a%27&fields=id%2Cname
#
# jq 1.6's @uri leaves apostrophes; encode them so a Drive q= is the same as on 1.7.
to_entries
| map("\(.key)=\(.value | tostring | @uri | gsub("'"; "%27"))")
| join("&")
