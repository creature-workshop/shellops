# True when a Google error envelope blames the page token: its first
# error sits at the pageToken parameter.
((.error.errors // [])[0].location // "") == "pageToken"
