# Parse JSON from text that may be wrapped in a markdown code fence.
# Trims whitespace, tries fromjson, then strips one fence (``` or ```lang ...)
# and parses the inner body. Input is read raw (-Rs); output is compact JSON.
def trim: gsub("^\\s+";"") | gsub("\\s+$";"");
def strip_fence:
  trim
  | if test("^```") then
      sub("^```[A-Za-z0-9]*[[:space:]]*\n";"")
      | sub("\n[[:space:]]*```[[:space:]]*$";"")
    else . end
  | trim;
. as $raw
| try ($raw | trim | fromjson) catch ($raw | strip_fence | fromjson)
