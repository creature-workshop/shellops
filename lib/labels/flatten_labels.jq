# Flatten a merged label tree into [{name, color, description}] records.
# Each name is "category/item"; all items in a category share its color.

[
  to_entries[]
  | .key as $category
  | .value.color as $color
  | (.value.items // {} | to_entries[])
  | {
      name: ($category + "/" + .key),
      color: $color,
      description: .value
    }
]
