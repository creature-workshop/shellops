# The tabs of a spreadsheet as one row each, flattened from the properties
# spreadsheets.get answers with; a tab Google leaves unmarked is not hidden
# and has nothing frozen.
#
#   {"sheets":[{"properties":{"sheetId":0,"title":"Targets","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}
#     ->  [{"sheetId":0,"title":"Targets","index":0,"hidden":false,"rowCount":1000,"columnCount":26,"frozenRows":0,"frozenColumns":0}]

# One row, from one tab's properties.
def tab:
  {
    sheetId: .sheetId,
    title: .title,
    index: .index,
    hidden: (.hidden // false),
    rowCount: .gridProperties.rowCount,
    columnCount: .gridProperties.columnCount,
    frozenRows: (.gridProperties.frozenRowCount // 0),
    frozenColumns: (.gridProperties.frozenColumnCount // 0)
  };

[ .sheets[]? | .properties | tab ]
