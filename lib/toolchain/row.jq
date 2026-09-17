# One tool's row -- its registry entry read together with what
# its channel offers, so a caller binds every field it reads in one call.
# A tool the registry does not name, or a channel nothing registered, leaves
# the fields it would have filled null.
# Args: --arg tool <tool>
.registry[$tool] as $entry
| .channels[$entry.channel // ""] as $channel
| {
    tool:            $tool,
    entry:           $entry,
    channel:         $entry.channel,
    version:         $entry.version,
    override:        $entry.override,
    postinstall:     $entry.postinstall,
    origin_dir:      $entry.origin_dir,
    probe_fn:        $channel.probe_fn,
    activate_fn:     $channel.activate_fn,
    install_fn:      $channel.install_fn,
    uninstall_fn:    $channel.uninstall_fn
  }
