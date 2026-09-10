# The cells of each range a batchGet answers with, one array of rows per
# range in the order asked; a range with nothing in it is an empty array.
#
#   {"valueRanges":[{"range":"Roles!A1:B1","values":[["a","b"]]},{"range":"Roles!Z9"}]}  ->  [[["a","b"]],[]]
[ .valueRanges[]? | (.values // []) ]
