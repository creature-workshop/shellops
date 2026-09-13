# The load lines the scanner printed, resolved to the tracked files they name,
# as [{from, to}] edges, sorted and unique. A target resolves when it is
# written under a declared root ("$SHELLOPS_DIR/lib/git/api.sh", with or
# without braces), or is a plain path, taken relative to the project. A
# target built from any other variable is invisible to a static read and is
# dropped, as is one naming no tracked file, and a file's load of itself.
#
# Input: two documents, one per line:
#        ["<file>\t<target>", ...]         the scanner's lines
#        [<file>, ...]                     the tracked tree, project-relative
# Args:  --argjson roots {<name>: <dir>}   variable name -> absolute directory
#        --arg proj <dir>                  the project root, absolute

# The root a target is written under and the rest of the target, or null.
def under_root($roots):
  . as $target
  | [ $roots
      | to_entries[]
      | .value as $dir
      | ("$" + .key + "/", "${" + .key + "}/") as $prefix
      | select($target | startswith($prefix))
      | { dir: $dir, rest: ($target | ltrimstr($prefix)) } ]
  | .[0];

# An absolute path as project-relative when it sits inside the project, and
# unchanged when it does not.
def relative_to($proj):
  if startswith($proj + "/") then ltrimstr($proj + "/") else . end;

# The project-relative path a target names, or null when no static read can
# tell.
def resolve($roots; $proj):
  under_root($roots) as $root
  | if $root != null then ($root.dir + "/" + $root.rest) | relative_to($proj)
    elif test("\\$") then null
    else ltrimstr("./")
    end;

input as $files
| ($files | map({ (.): true }) | add // {}) as $tracked
| [ .[]
    | split("\t") as [$from, $target]
    | ($target | resolve($roots; $proj)) as $to
    | select($to != null and $to != $from)
    | select($tracked[$to] // false)
    | { from: $from, to: $to }
  ]
| unique
