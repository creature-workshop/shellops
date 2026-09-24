# Orders a queue's entries by score: the highest priority first, then the
# earliest readiness, then the lowest iid, so entries scored equal keep a
# fixed order. A missing priority or readiness counts as 0.

sort_by([-(.priority // 0), (.ready_at // 0), .iid])
