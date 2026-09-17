# The curl arguments a request's further headers take: -H and one "name: value"
# for each, in the order the options name them. An empty array when the options
# name none, so the caller appends nothing.
#
# Input: the request options.

[ (.headers // {}) | to_entries[] | ("-H", "\(.key): \(.value)") ]
