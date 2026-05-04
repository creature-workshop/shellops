# Extract internal path dependencies between workspace members.
# Input: cargo metadata JSON (--no-deps)
# Output: [{consumer: "<manifest_path>", dep: "<crate_name>"}, ...]

.workspace_members as $members |
(.packages | map(select(.id as $id | $members | index($id))) | map(.name)) as $names |

[
  .packages[]
  | select(.id as $id | $members | index($id))
  | . as $pkg
  | .dependencies[]?
  | select(.path != null)
  | select(.name as $d | $names | index($d))
  | {
      consumer: $pkg.manifest_path,
      dep: .name
    }
]
