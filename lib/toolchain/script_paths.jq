# The resolver with each tool's installer and uninstaller script path
# recorded on its registry entry, and every complaint about a script channel
# tool with no plugin and no script, or a script with no counterpart, as
# {resolver, errors}.
# Args: --argjson plugins <names> --arg installers <paths>
#       --arg uninstallers <paths> --arg scripts_dir <dir>
# $plugins is the array of tool names a registered tool plugin provisions.
# The two path arguments are newline-separated lists of script files, the
# project's last so that its scripts win.

# The tool a script path names: its basename without $suffix.
def tool_of($suffix):
  sub("^.*/"; "")
  | rtrimstr($suffix);

# {tool: path} for every path in the newline-separated $list, by the tool
# each path names.
def by_tool($list; $suffix):
  reduce ($list | split("\n")[] | select(length > 0)) as $path (
    {};
    .[$path | tool_of($suffix)] = $path
  );

# The input registry with $field recorded on $tool when $scripts has a path
# for it; a tool the registry does not name is left out.
def with_path($scripts; $field; $tool):
  if has($tool) then
    .[$tool][$field] = $scripts[$tool]
  else
    .
  end;

# The input registry with $field recorded on each tool $scripts has a path
# for.
def with_paths($scripts; $field):
  reduce ($scripts | keys[]) as $tool (
    .;
    with_path($scripts; $field; $tool)
  );

# The input registry with both script paths recorded.
def with_scripts($installers; $uninstallers):
  with_paths($installers; "installer_path")
  | with_paths($uninstallers; "uninstaller_path");

# Whether a registered tool plugin provisions $tool.
def has_plugin($tool):
  $plugins | index($tool) != null;

# Whether the input registry entry's tool is installed by a script.
def is_script_tool:
  .channel == "script" or .channel == "local";

# The complaint about $tool having no $suffix script in $scripts, or nothing
# when it has one.
def missing($scripts; $tool; $suffix):
  if $scripts[$tool] == null then
    "script tool '\($tool)' is missing a \($suffix) in \($scripts_dir)"
  else
    empty
  end;

# One complaint per script channel tool of $registry that no plugin
# provisions and $installers or $uninstallers has no script for.
def missing_scripts($registry; $installers; $uninstallers):
  [ $registry
    | keys[]
    | select($registry[.] | is_script_tool)
    | select(has_plugin(.) | not)
    | missing($installers; .; ".installer.sh"),
      missing($uninstallers; .; ".uninstaller.sh")
  ];

# One complaint per tool of $present that $counterpart holds no script for.
def unpaired($present; $counterpart; $present_suffix; $counterpart_suffix):
  [ $present
    | keys[]
    | select($counterpart[.] == null)
    | "Found \(.)\($present_suffix) but no matching \(.)\($counterpart_suffix)"
  ];

# Every complaint: the script tools with neither a plugin nor their
# scripts, then the scripts with no counterpart, installers first.
def complaints($registry; $installers; $uninstallers):
  missing_scripts($registry; $installers; $uninstallers)
  + unpaired($installers; $uninstallers; ".installer.sh"; ".uninstaller.sh")
  + unpaired($uninstallers; $installers; ".uninstaller.sh"; ".installer.sh");

. as $resolver
| by_tool($installers; ".installer.sh") as $installer_paths
| by_tool($uninstallers; ".uninstaller.sh") as $uninstaller_paths
| {
    resolver: ($resolver | .registry |= with_scripts($installer_paths; $uninstaller_paths)),
    errors: complaints($resolver.registry; $installer_paths; $uninstaller_paths)
  }
