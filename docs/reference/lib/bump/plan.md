# lib/bump/plan.sh (fragment)

The version ops git-bump plans against the repository it runs in:
manifest.json's version when that already outranks the newest tag, and
otherwise the bump the flags name -- or, with no flag at all, the dev-gravity
increment -- advanced to a slot no tag holds.

This is the planner a person runs by hand, so it reads the repository where
bump__compute_next_version is handed everything it needs.

## Public functions

### `bump__plan_bump`

*Undocumented.*

### `bump__use_project_manifest`

*Undocumented.*

## Private functions

- `__bump__plan_auto_bump`

