# lib/bump/plan.sh (fragment)

The version ops git-bump plans against the repository it runs in:
manifest.json's version when that already outranks the newest tag, and
otherwise the bump the flags name -- or, with no flag at all, the dev-gravity
increment -- advanced to a slot no tag holds.

This is the planner a person runs by hand, so it reads the repository where
compute_next_version is handed everything it needs.

## Public functions

### `plan_bump`

*Undocumented.*

### `use_project_manifest`

*Undocumented.*

## Private functions

`__bump_api__plan_auto_bump`

