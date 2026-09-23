# lib/targets/api.sh (module)

Targets: the things a promoted commit is put on. A ladder (lib/promotion/
api.sh) says which targets a tag at a rung points to at each site; a target
plugin says how a commit reaches one of its kind. A target is a struct whose
`.kind` names the plugin and whose other fields are what that plugin reads:
a forge-branch target is a branch on a forge, a datacenter target on another
ladder is a region and a platform. The kind reads `.kind` and nothing else;
what a target's fields are, and whether it carries them, is the plugin's.

A target plugin is a plugin of kind target (lib/kinds/api.sh says how a kind
loads), a file named <name>.target.op.sh defining @target.<name>() with
these roles:

  @summary                 The kind of target in one line. This is what a
                           listing prints.
  @reach <target> <commit> Makes <commit> what <target> shows. Prints
                           nothing; the log says what happened. Fails,
                           saying why, when the target lacks a field it
                           needs or cannot be reached.

Importing this module loads every target plugin under lib/.

## Public functions

### `targets__load`

Loads and registers the target plugin <name>, whose file has been imported.
See kinds__load.

### `targets__load_targets`

Finds and loads every target plugin under <root>. See kinds__scan.

### `targets__names`

Prints the names of every target plugin, as a struct array, in load order.

### `targets__summary`

Prints the target plugin <name>'s @summary, one line.

### `targets__kind_of`

Prints the kind of <target>: the plugin its `.kind` names. Fails when the
target names none, or one no plugin is registered under.

  targets__kind_of '{"kind": "forge-branch", "branch": "staging"}'  ->  forge-branch

Usage: targets__kind_of <target>

### `targets__reach`

Makes <commit> what <target> shows, through the plugin the target's kind
names. Non-zero when the target names no known kind or cannot be reached.

Usage: targets__reach <target> <commit>

### `targets__reach_all`

Reaches every target in <targets>, a struct array, with <commit>, in order;
one that cannot be reached stops the ones after it. Non-zero when any is
refused. An empty array is reached at once.

Usage: targets__reach_all <targets> <commit>

### `targets__describe`

Prints one line per target plugin: its name and its summary.

## Private functions

- `__targets__refused`
- `__targets__describe`

