# One row per protected range across the tabs: its id, the tab it sits
# on, its description, whether it only warns, and its grid range.
[
  .sheets[]
  | .properties.title as $tab
  | (.protectedRanges // [])[]
  | {
      protectedRangeId,
      tab: $tab,
      description: (.description // ""),
      warningOnly: (.warningOnly // false),
      range
    }
]
