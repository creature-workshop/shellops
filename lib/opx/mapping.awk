# mapping.awk -- how a JSON value is laid out as an OPX tree, shared by the
# two translators so what one writes the other reads back.
#
# An object is a composite whose children carry its keys as their roles, and
# an array a composite whose children are all "item". A key that is no legal
# role ("test/a.bats", "recorded_at"), or that is one of the two roles the
# mapping keeps for itself, is an "entry" holding its "name" and its "value":
#
#   {"runner":"bats","tests":{"test/a.bats":{"reads":["lib/a.sh"]}}}
#
#   aaaaa 0.value
#   aaaab 1.runner:string."bats"
#   aaaac 1.tests
#   aaaad 2.entry
#   aaaae 3.name:string."test/a.bats"
#   aaaaf 3.value
#   aaaag 4.reads
#   aaaah 5.item:string."lib/a.sh"
#
# A number is "int" when it is written as one and "number" otherwise, its
# text kept as written. OPX names no null and cannot tell an empty object
# from an empty array, so the mapping adds three leaves: "null.null",
# "object.empty" and "array.empty".

# The role of every element of an array.
function opx_item_role() {
  return "item"
}

# The role of an object member whose key is carried as a value.
function opx_entry_role() {
  return "entry"
}

# The role, under an entry, of the member's key.
function opx_name_role() {
  return "name"
}

# The role, under an entry, of the member's value.
function opx_value_role() {
  return "value"
}

# Whether an object key can be its member's role: a legal role that the
# mapping does not keep for itself.
function opx_key_is_role(key) {
  if (key == opx_item_role() || key == opx_entry_role()) {
    return 0
  }
  return key ~ /^[a-z][a-z0-9-]*$/
}
