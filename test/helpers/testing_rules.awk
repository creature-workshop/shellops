# Calls one function of lib/testing/testing.awk with the arguments given,
# and prints what it returns as a document, for the tests of those
# functions. Loaded after testing.awk.
#
# Input: the arguments of the call, a list. An argument that is a list is
#        given to the function as a node.
# Args:  call, the name of the function.
#
#   call is covers, and the input is ["lib", "lib/string/api.sh"]  ->  true

function main(line) {
  tree_line(line)
}

# The node of argument n of the call, counted from 1.
function argument_node(n) {
  return child(ROOT, (n - 1) "")
}

# The text of argument n of the call, counted from 1.
function argument(n) {
  return text_of(argument_node(n))
}

# Prints a yes or a no as the document true or false.
function print_bool(value) {
  print "0.:bool=" (value ? "true" : "false")
}

# Prints a text as a document.
function print_text(text) {
  print "0.:str=" wrap(text)
}

# Prints a path and every directory above it as a list.
function print_ancestors(path, __list, __count) {
  __count = ancestors(path, __list)
  print_texts(__list, __count, -1)
}

# Calls the function named, and returns 0 when there is no such function.
function call_rule(name) {
  if (name == "base_name") {
    print_text(base_name(argument(1)))
  } else if (name == "stem") {
    print_text(stem(argument(1)))
  } else if (name == "ancestors") {
    print_ancestors(argument(1))
  } else if (name == "covers") {
    print_bool(covers(argument(1), argument(2)))
  } else if (name == "covered_by") {
    print_bool(covered_by(argument_node(1), argument(2)))
  } else if (name == "glob_matches") {
    print_bool(glob_matches(argument(1), argument(2)))
  } else if (name == "matches_any") {
    print_bool(matches_any(argument(1), argument_node(2)))
  } else {
    return 0
  }

  return 1
}

BEGIN {
  ROOT = tree_open()
}

END {
  if (REFUSED) {
    exit 1
  }
  if (!call_rule(arg("call"))) {
    refuse("testing_rules.awk has no rule named " arg("call"))
    exit 1
  }
}

{ main($0) }
