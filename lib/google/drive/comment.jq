# A comment, or a listing of them, with resolved marked on every thread:
# Google leaves it out of a thread no reply has resolved.
#
#   {"id":"AAAB","content":"Split the comp column"}  ->  {"id":"AAAB","content":"Split the comp column","resolved":false}
#   [{"id":"AAAB","resolved":true},{"id":"AAAC"}]     ->  [{"id":"AAAB","resolved":true},{"id":"AAAC","resolved":false}]

# One thread, resolved marked.
def marked:
  . + { resolved: (.resolved // false) };

if type == "array" then map(marked) else marked end
