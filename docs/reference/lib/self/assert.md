# lib/self/assert.sh (module)

Asserting that ops.lock-provisioned tools are present.

Tools are pinned in ops.lock and installed by `ops install`; building them on
demand from inside an action puts an unrelated dependency tree on the critical
path of the job that needs it, and hides the pin from the lockfile that is
supposed to own it. So the functions here only assert, and every failure names
the ops.lock entry that provisions the missing tool. Domain libs wrap
self__assert_tool in a named assertion (rust__assert_cargo_tool,
node__assert_node, vercel__assert_cli) that supplies their channel and suggested
entry fields.

## Public functions

### `self__assert_tool`

Asserts that <tool> is on PATH. On a miss, renders the standard error, the
`ops install` provision hint, the suggested ops.lock entry when <channel> is
given, and any extra hint lines, then returns 1.

args:
  $1  Tool name, as `command -v` finds it and ops.lock pins it
  $2  ops.lock channel for the suggested entry; "" skips the suggestion
  $3  Entry fields as a struct; "" renders an empty entry
  $@  Extra hint lines, rendered last

  self__assert_tool cargo-fuzz cargo-binstall "$(@obj '.version' '<version>')"

| Argument | Meaning |
| --- | --- |
| `$1` | Tool name, as `command -v` finds it and ops.lock pins it |
| `$2` | ops.lock channel for the suggested entry; "" skips the suggestion |
| `$3` | Entry fields as a struct; "" renders an empty entry |
| `$@` | Extra hint lines, rendered last |

### `self__hint_lock_entry`

Renders the "add it to your ops.lock" hint block: the suggestion line, a blank
spacer, then the <channel>.<tool> entry carrying the fields in <entry>,
pretty-printed one hint line at a time.

args:
  $1  Tool name (the entry's key under the channel)
  $2  ops.lock channel (the entry's top-level key)
  $3  Entry fields as a struct; "" renders an empty entry

  self__hint_lock_entry vercel script "$(@obj '.version' '<version>')"

| Argument | Meaning |
| --- | --- |
| `$1` | Tool name (the entry's key under the channel) |
| `$2` | ops.lock channel (the entry's top-level key) |
| `$3` | Entry fields as a struct; "" renders an empty entry |

## Private functions


