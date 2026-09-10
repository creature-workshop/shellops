# The requests that name a new spreadsheet's first tabs from the titles
# on input: the default tab, $sheet_id, takes the first title, and each
# further title is a tab added beside it.
[{updateSheetProperties: {properties: {sheetId: $sheet_id, title: .[0]}, fields: "title"}}]
+ (.[1:] | map({addSheet: {properties: {title: .}}}))
