# lib/bump/labels.sh (fragment)

What a merge's labels say, before any version arithmetic reads them: whether a
label is present, the union of the labels across every merged code review, and
whether the set contradicts itself.

Its own module because nothing here looks at a version. The union and the
contradiction check also have to agree on counting distinct labels, so a
release planned from many merged reviews cannot false-trip the check.

## Public functions

### `bump__validate_meta_labels`

Validates that no contradictory meta labels are present.

Returns 0 on success, 1 on conflict with a message describing the issue.

Usage: bump__validate_meta_labels "$labels"

### `bump__aggregate_code_review_labels`

Folds the label arrays of every merged code review into a single
de-duplicated JSON array.

Pure function: no side effects, no API calls. Takes a JSON array of
merged-code-review records -- each shaped {iid, merged_at, labels:[...]}, where
.labels is the array of label name strings -- unions every record's labels and
removes duplicates, yielding one label array.

The union + de-dup matches how the bump logic reads labels:
__bump__infer_bump_level is presence-based (a single max bump), so N feature
code reviews collapse to one minor, and a label repeated across code reviews
(e.g. meta/promote on two) does not false-trip bump__validate_meta_labels, which
counts distinct meta labels.

Usage: bump__aggregate_code_review_labels "$merged_code_reviews_json"  # -> ["type/feature","crit/breaking"]

## Private functions

- `__bump__concat_labels`
- `__bump__has_label`
- `__bump__label_eq`
- `__bump__has_any_label`

