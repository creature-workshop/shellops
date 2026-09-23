# lib/structs/type.sh (fragment)

Types: a struct scalar is a plugin of kind type (lib/kinds/api.sh says how a
kind loads), a file named <name>.type.op.sh declaring @type.<name>() whose
inner functions are its roles:

  @is <value>       Succeeds quietly when <value> spells a struct value of
                    the type, fails quietly otherwise. Required.
  @from <value>     Prints the struct value made from the shell value
                    <value>, or fails quietly when no value of the type can
                    be made from it. Required; a type whose struct spelling
                    is its shell spelling prints the value once @is accepts
                    it.
  @default          Prints the type's zero value, what the constructor
                    answers with no argument. A type without one has no zero
                    value, and the constructor refuses.
  @new <args>...    Prints a struct value of the type built from several
                    parts, or fails quietly. When a type defines it, the
                    constructor hands every call to it and holds the answer
                    to @is; without it, @from takes one value and @default
                    takes none.
  @values           Prints the closed set of the type's values, as a struct
                    array; only a type over a closed set has it.

A role calls a sibling by its @ name and another type's role by its plain
name, int_is. What loads is the lowered form under the owner's
.ops/__unp@cked__/, unpacked from the bundle ops compile writes
(lib/kinds/lower.sh says how; ADR 000037 and ADR 000038 say where): the
plain functions <name>_<role>, which @load_types reads for a library
directory and @load_type registers by name. A load binds two names a caller writes: @is_<name>, the is role,
and @<name>, the constructor. With a value the constructor prints what
from makes of it, naming the type when from makes nothing; with none it
prints the default; a type with new answers every call through it. The
four struct scalars, bool, int, number and string, are the plugins under
lib/structs/types, loaded here at import from their lowered copies; @enum
declares a type at run time into the same registry, defining the plain
functions itself. A load is definitions in the calling shell, so importing
structs with every type loaded starts no subprocess, and neither does
constructing or checking a bool, an int or a number.

  @int 12        ->  12
  @is_int 4.5    ->  fails
  @bool          ->  false
  @string a b    ->  "a b"
  @types         ->  ["bool","int","number","string"]

## Public functions

### `@type_roles`

Prints the space-separated roles the type kind declares, what ops compile
holds a plugin to.

### `@type_required`

Prints the space-separated roles every type must define.

### `@load_type`

Loads the type <name>, whose lowered file has been sourced, and binds
@is_<name> and @<name>. A plugin that still spells its outer @type.<name>()
with the plain functions inside is loaded through it. Loading a type twice
is harmless. Fails, saying which, when the type leaves a required role out.

  . "$PROJ/.ops/__unp@cked__/lib/seconds.type.sh"
  @load_type seconds
  @seconds 30  ->  30

Usage: @load_type <name>

### `@types`

Prints the names of every loaded type, as a struct array, in load order.

### `@load_types`

Loads every type under the library directory <dir>, named as an import names
a module and read from the owner's compiled tree: <owner>/.ops/__unp@cked__/<dir
relative to the owner>, the owner being whichever of SHELLOPS_DIR and PROJ
the path sits under (ADR 000037). The lowered files there, <name>.type.sh,
load in name order and bind each: a directory of types is discovered, never
listed. The walk is a shell glob, so it starts no subprocess. Fails naming
the path when neither owner holds it, and on the first type that does not
load.

  @load_types "$PROJ/lib/types"

Usage: @load_types <dir>

## Private functions

- `__structs__type_bind`
- `__structs__type_construct`
- `__structs__type_new`
- `__structs__type_compiled_dir`
- `__structs__type_load_file`

