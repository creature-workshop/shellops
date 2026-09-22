# lib/kinds/api.sh (module)

Plugin kinds: what every kind of plugin shares, so a kind is its name, its
contract and nothing else.

A plugin of kind <kind> is a file named <name>.<kind>.op.sh defining one
function, @<kind>.<name>(), whose inner @-functions are its roles. Loading it
(kinds__load) turns each role into a plain function <prefix>_<role>, where
<prefix> is the name with dashes turned to underscores, checks the required
roles exist, and adds the name to the kind's list. kinds__scan finds every
plugin of a kind under a root and loads it; nothing lists plugins anywhere.

A plugin may spell its roles as those plain functions itself, <prefix>_<role>
inside @<kind>.<name>(), and load with kinds__load_flat, which calls the
outer, checks the required roles and adds the name, re-homing nothing: any
POSIX shell, no subprocess. A module declaring a plugin at run time, as
@enum declares a type, defines the plain functions and calls kinds__register;
a plugin spelled with inner @<role>() functions is lowered to them first by
kinds__lower (lower.sh), which ops compile runs.

Every plugin may declare @needs, the programs it runs, as a struct array; a
kind's contract need not mention it. kinds__assert_needs holds a plugin to
them before it runs, naming what to install when one is off the PATH.

A kind's own module names its roles, says what each means, and wraps these
in its own words (lib/profile/api.sh is one).

The registry is one variable per kind, __kinds__NAMES__<kind>, its plugins'
names space-joined in load order. A name holds no whitespace, so a load
appends and a read splits exactly, neither with a subprocess: a scan at
import costs the contract loads and a call costs the call.

## Public functions

### `kinds__prefix`

Prints the function prefix a plugin's roles live under: its name with dashes
turned to underscores.

    kinds__prefix fork-tree  ->  fork_tree

### `kinds__fn`

Prints the name of the plain function that is <role> for the plugin <name>.

    kinds__fn forks run  ->  forks_run

Usage: kinds__fn <name> <role>

### `kinds__load`

Loads and registers the plugin <name> of kind <kind>, whose file has been
imported. Does nothing when it is already registered, so importing a plugin
twice is harmless. Fails, saying which role is missing, when the plugin does
not answer the required roles.

args:
  $1  The kind
  $2  The plugin name
  $3  The space-separated roles the kind knows
  $4  The space-separated roles the kind requires

| Argument | Meaning |
| --- | --- |
| `$1` | The kind |
| `$2` | The plugin name |
| `$3` | The space-separated roles the kind knows |
| `$4` | The space-separated roles the kind requires |

### `kinds__load_flat`

Loads and registers the plugin <name> of kind <kind>, whose file has been
imported and whose outer function @<kind>.<name>() defines its roles as the
plain functions <prefix>_<role> itself. Calls the outer function, checks
the required roles are defined and adds the name to the kind's list,
re-homing nothing: the load runs in any POSIX shell and starts no
subprocess. Does nothing when the plugin is already registered. Fails,
saying which, when the plugin is not defined or leaves a required role out.

args:
  $1  The kind
  $2  The plugin name
  $3  The space-separated roles the kind requires

| Argument | Meaning |
| --- | --- |
| `$1` | The kind |
| `$2` | The plugin name |
| `$3` | The space-separated roles the kind requires |

### `kinds__register`

Registers <name> as a plugin of kind <kind> whose roles are defined already
as the plain functions <prefix>_<role>: what a load ends with, for a plugin
a module declares at run time (@enum declares a type this way). Does
nothing when the name is registered. Fails, naming the role, when a
required one is not defined.

args:
  $1  The kind
  $2  The plugin name
  $3  The space-separated roles the kind requires

| Argument | Meaning |
| --- | --- |
| `$1` | The kind |
| `$2` | The plugin name |
| `$3` | The space-separated roles the kind requires |

### `kinds__registered`

Prints true when a plugin <name> of kind <kind> is registered, false
otherwise.

Usage: kinds__registered <kind> <name>

### `kinds__known`

Prints true when any plugin of kind <kind> is registered, false otherwise:
whether the kind exists at all.

### `kinds__names`

Prints the names of every registered plugin of kind <kind>, as a struct
array, in the order they loaded. Empty for a kind nothing has loaded.

### `kinds__call`

Calls the role <role> of the plugin <name> of kind <kind> with the arguments
after them, returning what it returns. Fails, naming the known plugins, when
the kind or the plugin is unknown, and naming the role when the plugin
leaves it out, so a caller never reaches for a function that is not there.

Usage: kinds__call <kind> <name> <role> [args...]

### `kinds__answers`

Prints true when the registered plugin <name> of kind <kind> answers <role>,
false when it leaves that role out; how a kind asks an optional role before
calling it. Fails, saying which is unknown, when the plugin is not
registered.

    kinds__answers promotion default sites  ->  true

Usage: kinds__answers <kind> <name> <role>

### `kinds__require_known`

Succeeds quietly when the plugin <name> of kind <kind> is registered;
otherwise says which is unknown, the kind or the plugin, names the plugins
the kind has, and returns 1.

Usage: kinds__require_known <kind> <name> || exit 1

### `kinds__assert_needs`

Succeeds quietly when every program the plugin <name> of kind <kind> declares
in @needs is on the PATH, and for a plugin that declares none. Otherwise says
what is missing and what installs it, and returns 1.

    kinds__assert_needs profile forks   # ERROR: forks needs strace; install with ops install strace

Usage: kinds__assert_needs <kind> <name> || exit 1

### `kinds__scan`

Finds every <name>.<kind>.op.sh under <root>, imports each and loads the
plugin it defines under the name its filename carries, in sorted path order,
so a list reads the same on every machine. Fails when a plugin does not load.

args:
  $1  The kind
  $2  The root to search
  $3  The space-separated roles the kind knows
  $4  The space-separated roles the kind requires

| Argument | Meaning |
| --- | --- |
| `$1` | The kind |
| `$2` | The root to search |
| `$3` | The space-separated roles the kind knows |
| `$4` | The space-separated roles the kind requires |

### `kinds__scan_flat`

Finds every <name>.<kind>.op.sh under <root>, imports each and loads the
plugin it defines with kinds__load_flat, in sorted path order. Fails when a
plugin does not load.

args:
  $1  The kind
  $2  The root to search
  $3  The space-separated roles the kind requires

| Argument | Meaning |
| --- | --- |
| `$1` | The kind |
| `$2` | The root to search |
| `$3` | The space-separated roles the kind requires |

### `kinds__name_of`

Prints the plugin name a file carries: its filename without the directory
and without the .<kind>.op.sh suffix.

    kinds__name_of profile lib/forks/forks.profile.op.sh  ->  forks

Usage: kinds__name_of <kind> <file>

## Private functions

- `__kinds__prefix`
- `__kinds__fn`
- `__kinds__require_defined`
- `__kinds__append`
- `__kinds__is_registered`
- `__kinds__words`
- `__kinds__is_defined`
- `__kinds__needs_missing`
- `__kinds__collect_missing`
- `__kinds__scan`
- `__kinds__load_each`
- `__kinds__load_one`
- `__kinds__load_one_flat`

