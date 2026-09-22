# lib/kinds/lower.sh (module)

Lowering a structural contract to the plain functions a load reads (api.sh
says how a plugin loads). A plugin file declares @<kind>.<name>() whose inner
@<role>() functions are its roles. Lowering drops the outer, writes each role
as <name>_<role>() and each call to a role as a call to that name, and
carries everything else in the file through as it is. That is the shape the
engine emits once it compiles the contracts (ADR 000009); until then it is
written here, so a plugin spells its roles without the prefix and the
lowered copy is what loads, carried by the owner's bundle and unpacked
under .ops/__unp@cked__/ (ADR 000037, ADR 000038).

  kinds__lower type int "is from default" "is from" lib/structs/types/int.type.op.sh
    ->  int_is() { ... }
        int_from() { ... }
        int_default() { ... }

## Public functions

### `kinds__lower`

Prints the plain-function form of the plugin <name> of kind <kind> declared
in <file>. Fails, with a diagnostic on stderr naming kind, plugin and role,
when the file declares another plugin, defines a role the kind does not
declare, or leaves a required role out.

args:
  $1  The kind
  $2  The plugin name
  $3  The space-separated roles the kind declares
  $4  The space-separated roles the kind requires
  $5  The plugin file, named in the lowered file's header as given

| Argument | Meaning |
| --- | --- |
| `$1` | The kind |
| `$2` | The plugin name |
| `$3` | The space-separated roles the kind declares |
| `$4` | The space-separated roles the kind requires |
| `$5` | The plugin file, named in the lowered file's header as given |

## Private functions


