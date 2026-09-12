# The labels on the pull request a workflow run is for, read off the event
# payload GitHub Actions writes; an empty array when the event is not a pull
# request's.

[.pull_request.labels[]?.name]
