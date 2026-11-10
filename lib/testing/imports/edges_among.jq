# The edges every provider read, kept to the ones between tracked files: an
# edge whose target git does not track, or a file's load of itself, joins
# nothing. Sorted and unique.
#
# Input: two documents, a blank line between them:
#        [{from, to}, ...]                 the providers' edges, concatenated
#        [<file>, ...]                     the tracked tree, project-relative

input as $files
| ($files | map({ (.): true }) | add // {}) as $tracked
| map(select(($tracked[.to] // false) and .from != .to))
| unique
