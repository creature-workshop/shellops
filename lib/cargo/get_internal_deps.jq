# Extract internal path dependencies between workspace members.
# Input: cargo metadata JSON (--no-deps)
# Output: [{consumer: "<manifest_path>", dep: "<crate_name>"}, ...]

(.workspace_members | map(split(" ")[0])) as $members |

[
  .packages[]
  | select(.name as $n | $members | index($n))
  | . as $pkg
  | .dependencies[]?
  | select(.path != null)
  | select(.name as $d | $members | index($d))
  | {
      consumer: $pkg.manifest_path,
      dep: .name
    }
]
