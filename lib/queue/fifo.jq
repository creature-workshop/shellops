# Orders a queue's entries by readiness alone: the earliest first, then the
# lowest iid. A missing readiness counts as 0.

sort_by([(.ready_at // 0), .iid])
