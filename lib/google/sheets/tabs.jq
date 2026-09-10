# The tabs of a spreadsheet as one row each, flattened from the properties
# spreadsheets.get answers with; a tab Google leaves unmarked is not hidden.
#
#   {"sheets":[{"properties":{"sheetId":0,"title":"Targets","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}
#     ->  [{"sheetId":0,"title":"Targets","index":0,"hidden":false,"rowCount":1000,"columnCount":26}]

# One row, from one tab's properties.
def tab:
  {
    sheetId: .sheetId,
    title: .title,
    index: .index,
    hidden: (.hidden // false),
    rowCount: .gridProperties.rowCount,
    columnCount: .gridProperties.columnCount
  };

[ .sheets[]? | .properties | tab ]
