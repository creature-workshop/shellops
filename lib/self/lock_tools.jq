# The tools a resolver's registry names, by channel: the map .ops/lock keeps
# under dependencies.tools. Each entry loses the channel it was filed under,
# which becomes its key, and the directory it was read from, which is a fact
# about one checkout and not about the tool.

reduce to_entries[] as $entry ({};
  .[$entry.value.channel][$entry.key] = ($entry.value | del(.channel, .origin_dir))
)
