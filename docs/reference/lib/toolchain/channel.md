# lib/toolchain/channel.sh (module)

The channel kind: how ops install provisions a tool, chosen by the channel
its ops.lock entry sits under.

A channel is a tool that installs other tools, so the kind is a superset of
the tool kind (lib/toolchain/tool.sh): a channel plugin answers the tool
roles about itself, and these about the tools it installs. It is a file
named <name>.channel.op.sh defining @channel.<name>() with:

  @summary                        What the channel installs, in one line.
  @aliases                        Other names a lock may use for this
                                  channel, as a struct array.
  @install_tool <tool> <entry>    Provisions the tool from its ops.lock
                                  entry. Non-zero fails it.
  @uninstall_tool <tool> <entry>  Removes the tool.
  @probe <tool> <entry>           Prints true when the tool is installed,
                                  false otherwise. A channel that leaves it
                                  out has its tools judged by a command of
                                  their name being on PATH.
  @activate <tool> <entry>        Run for a tool the probe found installed,
                                  in place of the installer, for a channel
                                  whose installed tools still record their
                                  environment in the checkout.
  @dependency                     The tool this channel is: rustup for
                                  cargo-install, node for npm. Every tool
                                  of the channel needs it first.
  @dependency_default             The lock entry that registers the
                                  dependency when no lock names it.
  @install, @uninstall,           The tool roles, about the channel itself.
  @installed <entry>              A channel that leaves @installed out is
                                  installed when its dependency is on PATH,
                                  and always when it names none: the
                                  script channel needs only sh.

A plugin sits beside the module it installs through, lib/node/
npm.channel.op.sh for npm, and importing this module loads every one under
lib/; a project's own load from its channels directory when ops install
asks. A lock names a channel by its plugin name or by an alias the plugin
declares, and every function here takes either.

## Public functions

### `toolchain__channel__load`

Loads and registers the channel plugin <name>, whose file has been
imported, and records the aliases it declares. See kinds__load.

### `toolchain__channel__load_all`

Finds and loads every channel plugin under <root>, recording their aliases;
a root that is not a directory holds none. See kinds__scan.

### `toolchain__channel__plugin_of`

Prints the plugin name the channel <name> resolves to: the name itself, or
the plugin an alias of that name was declared by. A name no plugin carries
prints as itself, so the call that follows refuses it by that name.

    toolchain__channel__plugin_of local  ->  script

### `toolchain__channel__names`

Prints the names of every channel plugin, as a struct array, in load order.
Aliases are not among them.

### `toolchain__channel__known_names`

Prints the names and aliases every lock may name a channel by, as a struct
array: the plugin names in load order, then the aliases in the order they
were declared.

### `toolchain__channel__known`

Prints true when a lock may name a channel <name>: a plugin is registered
under it, or an alias declares it. False otherwise.

### `toolchain__channel__answers`

Prints true when the channel <name> is known and answers <role>, false when
it is unknown or leaves that role out.

    toolchain__channel__answers npm probe  ->  true

Usage: toolchain__channel__answers <name> <role>

### `toolchain__channel__summary`

Prints the channel <name>'s @summary, one line.

### `toolchain__channel__install_tool`

Runs the channel <name>'s @install_tool over <tool> and <entry>, returning
what it returns. Fails, naming the known channels, when the name is
unknown.

Usage: toolchain__channel__install_tool <name> <tool> <entry>

### `toolchain__channel__uninstall_tool`

Runs the channel <name>'s @uninstall_tool over <tool> and <entry>,
returning what it returns.

Usage: toolchain__channel__uninstall_tool <name> <tool> <entry>

### `toolchain__channel__installed`

Prints true when the channel <name> is itself installed and can provision
tools: as its @installed judges when it answers one, otherwise by a
command named after its dependency being on PATH, and always for a
channel that names no dependency.

    toolchain__channel__installed npm  ->  true, once node is on PATH

### `toolchain__channel__assert_installed`

Succeeds quietly when the channel <name> is installed; otherwise says what
it needs and what installs it, and returns 1.

    toolchain__channel__assert_installed npm
      # ERROR: channel npm needs node; install with ops install node

### `toolchain__channel__probe`

Prints the channel <name>'s @probe over <tool> and <entry>: true when the
tool is installed, false otherwise. Fails when the channel leaves the role
out; ask toolchain__channel__answers first.

Usage: toolchain__channel__probe <name> <tool> <entry>

### `toolchain__channel__activate`

Runs the channel <name>'s @activate over the installed <tool> and its
<entry>, returning what it returns. Fails when the channel leaves the role
out; ask toolchain__channel__answers first.

Usage: toolchain__channel__activate <name> <tool> <entry>

### `toolchain__channel__dependency`

Prints the tool every tool of the channel <name> needs first, or nothing
for a channel that names none.

    toolchain__channel__dependency npm  ->  node

### `toolchain__channel__dependency_default`

Prints the lock entry that registers the channel <name>'s dependency when
no lock names it, or nothing for a channel that declares none.

### `toolchain__channel__table`

Prints what every loaded channel obliges its tools to, as a struct object
keyed by every name and alias a lock may use: the dependency and the
dependency default each declares, and an empty object for a channel that
declares neither. The resolver carries this under .channels, so the
toolchain's jq programs join a tool to its channel's needs in one read.

    toolchain__channel__table
      ->  {"npm":{"dependency":"node"},"script":{},"local":{}, ...}

## Private functions

- `__toolchain__channel__record_wrapped_aliases`
- `__toolchain__channel__record_aliases`
- `__toolchain__channel__record_alias`
- `__toolchain__channel__on_path`
- `__toolchain__channel__table_row`

## Constants and variables

### `__toolchain__channel__ALIASES` (private constant)

Every alias any loaded channel declares, as space-joined <alias>=<name>
pairs in load order. An alias holds no whitespace and no equals sign, so a
read splits exactly.

