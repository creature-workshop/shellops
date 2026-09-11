# One row per filter view across the tabs: its id, the tab it sits on,
# its title, and its grid range.
[
  .sheets[]
  | .properties.title as $tab
  | (.filterViews // [])[]
  | {filterViewId, tab: $tab, title, range}
]
