# The manifest reader's records resolved to [{from, to}] edges between
# manifests, sorted and unique: a path dependency names the manifest under
# the path, relative to the depending manifest's directory, and a
# `workspace = true` dependency names the path the nearest enclosing
# workspace root declares for it, relative to the root. A dependency the
# root declares without a path, or that no root declares, comes from a
# registry and joins nothing.
#
# Input: ["<kind>\t<manifest>\t<name>[\t<path>]", ...]   manifest_deps.awk's lines

def record:
  split("\t") | { kind: .[0], manifest: .[1], name: .[2], path: .[3] };

# The directory a project-relative manifest sits in ("." at the root).
def dirname:
  if contains("/") then sub("/[^/]*$"; "") else "." end;

# A path with its "." and ".." segments folded away.
def normalize:
  split("/")
  | reduce .[] as $part ([];
      if $part == "" or $part == "." then .
      elif $part == ".." then .[:-1]
      else . + [$part] end)
  | join("/");

# The manifest at $rel under $dir.
def manifest_at($dir; $rel):
  ([$dir, $rel] | join("/") | normalize) + "/Cargo.toml";

# True when $dir is $file's directory or one above it.
def encloses($dir; $file):
  $dir == "." or ($file | startswith($dir + "/"));

# The workspace roots, each with its directory and the paths it declares.
def roots($records):
  [ $records[] | select(.kind == "root") ]
  | group_by(.manifest)
  | map({ dir: (.[0].manifest | dirname),
          paths: (map({ (.name): .path }) | add) });

# The manifest a `workspace = true` dependency names: the declaration of the
# nearest root enclosing the manifest, or null.
def workspace_target($roots; $record):
  [ $roots[]
    | select(encloses(.dir; $record.manifest) and (.paths[$record.name] != null)) ]
  | sort_by(.dir | length)
  | last
  | if . == null then null else manifest_at(.dir; .paths[$record.name]) end;

def target($roots; $record):
  if $record.kind == "dep" then manifest_at($record.manifest | dirname; $record.path)
  elif $record.kind == "workspace" then workspace_target($roots; $record)
  else null end;

map(record) as $records
| roots($records) as $roots
| [ $records[]
    | target($roots; .) as $to
    | select($to != null)
    | { from: .manifest, to: $to } ]
| unique
