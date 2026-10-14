# The tools a resolver's registry names, by channel: the map .ops/lock keeps
# under dependencies.tools. Each entry loses the channel it was filed under,
# which becomes its key, and what is a fact about one checkout and not about
# the tool: the directory the declaration was read from, and the installer
# and uninstaller scripts the resolver found for it, which it finds again
# from the plugins on every run. The git channel's trees are left out: they
# are recorded under dependencies.git, with the run-time ones.

reduce to_entries[] as $entry ({};
  .[$entry.value.channel][$entry.key] = (
    $entry.value | del(.channel, .origin_dir, .installer_path, .uninstaller_path)
  )
)
| del(.git)
