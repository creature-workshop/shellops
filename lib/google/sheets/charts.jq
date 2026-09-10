# The charts embedded in the tab $sheet_id: each its id, its title, and
# the cell it is anchored on.
[
  .sheets[]
  | select(.properties.sheetId == $sheet_id)
  | (.charts // [])[]
  | {
      chartId,
      title: (.spec.title // ""),
      anchor: ((.position.overlayPosition.anchorCell // {}) | {rowIndex: (.rowIndex // 0), columnIndex: (.columnIndex // 0)})
    }
]
