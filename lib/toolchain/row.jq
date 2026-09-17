# One tool's row -- its registry entry read field by field, so a caller
# binds every field it reads in one call. A tool the registry does not name
# leaves the fields it would have filled null.
# Args: --arg tool <tool>
.registry[$tool] as $entry
| {
    tool:            $tool,
    entry:           $entry,
    channel:         $entry.channel,
    version:         $entry.version,
    override:        $entry.override,
    postinstall:     $entry.postinstall,
    origin_dir:      $entry.origin_dir
  }
