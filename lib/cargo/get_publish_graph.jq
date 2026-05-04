# Build a dependency graph of publishable workspace members.
# Input: cargo metadata JSON (--no-deps)
# Output: [{name: "<crate>", deps: ["<dep_crate>", ...]}, ...]

(.workspace_members | map(split(" ")[0])) as $members |

# Filter to workspace members only
[.packages[] | select(.name as $n | $members | index($n))] |

# Exclude crates that opt out of publishing
[.[] | select(.publish != false and .publish != ["false"] and .publish != [])] |

. as $publishable |
($publishable | map(.name)) as $names |

[
  $publishable[]
  | {
      name: .name,
      deps: [
        .dependencies[]?
        | select(.path != null)
        | .name
      ] | [.[] | select(. as $d | $names | index($d))]
    }
]
