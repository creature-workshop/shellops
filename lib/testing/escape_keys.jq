# escape_keys.jq -- the join keys a list of failing JUnit classnames reads as,
# under one escape-key strategy, sorted and deduplicated.
#
#   input:  [<classname>, ...] -- as junit_failures.awk printed them
#   $key:   "file-path" -- a classname is the test file itself
#           "package"   -- a classname is a cargo package with an optional
#                          ::binary suffix; the package half is the key
#
#   ["cli::ops_cli", "errors"] under "package"  ->  ["cli", "errors"]

# The package half of a package::binary classname.
def package_of:
  split("::")[0];

# The classnames as keys under the strategy.
def keys_under($key):
  if $key == "package" then map(package_of)
  else .
  end;

keys_under($key) | unique
