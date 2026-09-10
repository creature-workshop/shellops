# Whether a Google error envelope says the caller is over a rate limit, the
# one refusal Google asks to be retried: Sheets answers RESOURCE_EXHAUSTED,
# Drive a reason of rateLimitExceeded or userRateLimitExceeded. A daily,
# sharing or storage limit is not one; Google says not to retry those.
#
#   {"error":{"status":"RESOURCE_EXHAUSTED"}}                     ->  true
#   {"error":{"errors":[{"reason":"userRateLimitExceeded"}]}}     ->  true
#   {"error":{"errors":[{"reason":"sharingRateLimitExceeded"}]}}  ->  false

# The reasons Drive lists under the envelope, as strings.
def reasons:
  [ .error.errors[]? | .reason? | strings ];

# Whether Sheets says the quota is spent.
def resource_exhausted:
  .error.status? == "RESOURCE_EXHAUSTED";

# Whether Drive names one of the two rate limits worth another try.
def rate_limit_reason:
  reasons
  | any(. == "rateLimitExceeded" or . == "userRateLimitExceeded");

resource_exhausted or rate_limit_reason
