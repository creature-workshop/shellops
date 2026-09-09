# Whether a Google error envelope says the caller is over a rate limit, the
# one refusal Google asks to be retried: Sheets answers RESOURCE_EXHAUSTED,
# Drive a reason of rateLimitExceeded or userRateLimitExceeded. A daily,
# sharing or storage limit is not one; Google says not to retry those.
#
#   {"error":{"status":"RESOURCE_EXHAUSTED"}}                     ->  true
#   {"error":{"errors":[{"reason":"userRateLimitExceeded"}]}}     ->  true
#   {"error":{"errors":[{"reason":"sharingRateLimitExceeded"}]}}  ->  false
(.error.status? == "RESOURCE_EXHAUSTED")
or ([.error.errors[]?.reason? | strings] | any(. == "rateLimitExceeded" or . == "userRateLimitExceeded"))
