#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

:<<'DOC'
Types: a struct scalar is a plugin of kind type (lib/kinds/api.sh says how a
kind loads), a file named <name>.type.op.sh defining @type.<name>() whose
roles are its plain functions, <name>_<role>:

  <name>_is <value>     Succeeds quietly when <value> spells a struct value
                        of the type, fails quietly otherwise. Required.
  <name>_from <value>   Prints the struct value made from the shell value
                        <value>, or fails quietly when no value of the type
                        can be made from it. Required; a type whose struct
                        spelling is its shell spelling prints the value once
                        its is accepts it.
  <name>_default        Prints the type's zero value, what the constructor
                        answers with no argument. A type without one has no
                        zero value, and the constructor refuses.
  <name>_values         Prints the closed set of the type's values, as a
                        struct array; only a type over a closed set has it.

Loading a type (@load_type) binds two names a caller writes: @is_<name>, the
is role, and @<name>, the constructor. With a value the constructor prints
what from makes of it, naming the type when from makes nothing; with none
it prints the default. The four struct scalars, bool, int, number
and string, are the plugins under lib/structs/types, loaded here at import.
A load is
definitions in the calling shell, so importing structs with every type
loaded starts no subprocess, and neither does constructing or checking a
bool, an int or a number.

  @int 12        ->  12
  @is_int 4.5    ->  fails
  @bool          ->  false
  @string a b    ->  "a b"
  @types         ->  ["bool","int","number","string"]
DOC

__structs__type__REQUIRED="is from"

:<<'DOC'
Loads the type <name>, whose plugin file has been imported, and binds
@is_<name> and @<name>. Loading a type twice is harmless. Fails, saying
which, when no @type.<name> is defined or it leaves a required role out.

  import "$PROJ/lib/seconds.type.op.sh"
  @load_type seconds
  @seconds 30  ->  30

Usage: @load_type <name>
DOC
@load_type() {
  kinds_load_flat type "$1" "$__structs__type__REQUIRED" || return 1
  __structs__type_bind "$1"
}

:<<'DOC'
Prints the names of every loaded type, as a struct array, in load order.
DOC
@types() {
  kinds_names type
}

:<<'DOC'
Defines @is_<name> as the type's is role and @<name> as its constructor, in
the calling shell. Each reaches the role through kinds_call, which holds the
name to the registry and names a role the type leaves out.
DOC
__structs__type_bind() {
  eval "@is_$1() { kinds_call type $1 is \"\$@\"; }"
  eval "@$1() { __structs__type_construct $1 \"\$@\"; }"
}

:<<'DOC'
The constructor of the type <name>: prints the struct value the type's from
makes of <value>, failing naming the type when it makes nothing; with no
value prints the type's default, failing when it has none.

Usage: __structs__type_construct <name> [value]
DOC
__structs__type_construct() {
  __structs__type_construct__name="$1"
  shift

  if [ "$#" -eq 0 ]; then
    kinds_call type "$__structs__type_construct__name" default
    return
  fi

  if ! kinds_call type "$__structs__type_construct__name" from "$1"; then
    error "@$__structs__type_construct__name: not of type $__structs__type_construct__name: $1"
    return 1
  fi
}

:<<'DOC'
The struct scalars, each imported by name so the load forks nothing; number
reads its integer part through int, so int loads before it.
DOC
import \
  "$__structs__DIR/types/bool.type.op.sh" \
  "$__structs__DIR/types/int.type.op.sh" \
  "$__structs__DIR/types/number.type.op.sh" \
  "$__structs__DIR/types/string.type.op.sh"

@load_type bool
@load_type int
@load_type number
@load_type string
