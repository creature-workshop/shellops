# The closed pull requests that merged at or after $since, shaped for the
# release chain: {iid, merged_at, labels: [name...]}. An empty $since means
# from genesis.
#
# Input: an array of pull requests as the pulls endpoint lists them.

def merged:
  select(.merged_at != null);

def since:
  select($since == "" or .merged_at >= $since);

def record:
  {iid: .number, merged_at: .merged_at, labels: [.labels[]?.name]};

[.[] | merged | since | record]
