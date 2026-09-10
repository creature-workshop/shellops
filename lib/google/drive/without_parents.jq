# A file patch with the parent moves taken out: what goes in the PATCH body
# once addParents and removeParents have moved to the query.
#
#   {"name":"x","addParents":"A","removeParents":"B"}  ->  {"name":"x"}
del(.addParents, .removeParents)
