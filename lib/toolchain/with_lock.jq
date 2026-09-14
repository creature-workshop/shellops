# The resolver with the tools <lock> names layered onto its registry. Each
# entry is the lock's own fields for that tool plus the channel it was listed
# under and the directory the lock sits in; a tool the registry already holds
# takes the lock's entry whole.
# Args: --argjson lock <lock> --arg origin_dir <dir>

# The registry entry for $tool, one of $channel's block of the lock.
def entry($channel; $tool):
  $tool.value + { channel: $channel.key, origin_dir: $origin_dir };

# The input entries with every tool of $channel's block of the lock added.
def with_channel($channel):
  reduce ($channel.value | to_entries[]) as $tool (
    .;
    .[$tool.key] = entry($channel; $tool)
  );

# The entries the whole lock names, keyed by tool.
def lock_entries:
  reduce ($lock | to_entries[]) as $channel (
    {};
    with_channel($channel)
  );

.registry += lock_entries
