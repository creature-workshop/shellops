# escape_keys.jq -- the join keys a list of failing JUnit classnames reads as,
# under one escape-key strategy.
#
#   input:  [<classname>, ...] -- as junit_failures.awk printed them
#   $key:   "file-path" -- a classname is the test file itself
#           "package"   -- a classname is a cargo package with an optional
#                          ::binary suffix; the package half is the key
#
#   ["cli::ops_cli", "errors"] under "package"  ->  ["cli", "errors"]

def package_of: split("::")[0];

if $key == "package" then map(package_of) else . end
| unique
