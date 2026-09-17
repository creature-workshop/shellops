# The models an Anthropic models listing names, as an array of id, in the order
# the API returned them, which is newest first. An account that lists none gives
# an empty array rather than nothing.
#
# Input: the response body of GET /v1/models.

[ .data[]? | { id: .id } ]
