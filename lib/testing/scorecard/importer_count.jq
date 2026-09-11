# The number of unlisted importer tests across the importers findings, for
# the summary's count.
#
# Input: the importers findings ([{area, importer, tests}, ...]).
[ .[].tests | length ] | add // 0
