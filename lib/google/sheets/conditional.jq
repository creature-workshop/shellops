# The conditional-format rules of the tab $sheet_id, each with the index
# Google addresses it by, in the order they apply.
[
  .sheets[]
  | select(.properties.sheetId == $sheet_id)
  | (.conditionalFormats // [])
  | to_entries[]
  | {index: .key} + .value
]
