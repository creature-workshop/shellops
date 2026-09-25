# lib/structs/enum.sh (fragment)

Enums: a closed set of words declared once as constants. @enum binds one
constant per member, PREFIX_MEMBER, to the member's word, so the function
that answers one and the case that dispatches on it read the same name, a
plain variable with no subshell behind it; a misspelt reference is unbound
rather than unmatched. @enum_values lists the set, @enum_check holds a word
from outside to it, and @enum_rank says where a word stands in the order the
members were declared in. A declaration runs at import in every process that
loads its module, so it is shell alone and starts no subprocess: its private
helpers hand a result back in a variable named for them, never on stdout.

An enum is a type (type.sh): a declaration registers PREFIX as one, its
from role @enum_check and its values @enum_values, so
kinds__call type PREFIX is <word> asks the set the way it asks any type.
Sourced by api.sh after type.sh, which owns the kind, and the constructor
@enum_values leans on.

  @enum __releases__TIP TAGGED RECORDED UNRELEASED
  case "$(releases__tip_state "$version")" in
    "$__releases__TIP_TAGGED") ... ;;
  esac

## Public functions

### `@enum`

Declare the enum PREFIX with the members that follow, binding PREFIX_MEMBER
to each member's word in the calling shell. A member is NAME, an upper-case
identifier whose word is its lower case, or NAME=word for a word of its
own. Declaring a prefix again with the same members is harmless; with
different ones it fails.

  @enum __pool__TAG FUZZ=fuzz-runner LANDING  ->  __pool__TAG_FUZZ=fuzz-runner, __pool__TAG_LANDING=landing

Usage: @enum <PREFIX> <MEMBER>[=<word>]...

### `@enum_values`

Prints the words of the enum PREFIX as a struct array, in declaration
order. Fails naming the prefix when no enum was declared under it.

  @enum_values __releases__TIP  ->  ["tagged","recorded","unreleased"]

### `@enum_check`

Prints <word> once the enum PREFIX is known to hold it: the check at a
boundary, where a word arrives from a file, a flag or an API. A word
outside the set fails naming the set.

  @enum_check __releases__TIP tagged  ->  tagged

Usage: @enum_check <PREFIX> <word>

### `@enum_rank`

Prints the rank of <word> in the enum PREFIX: its place in the order the
members were declared in, the first member ranking 0. An enum whose order
means something, a ladder of tiers or of severities, is compared by rank. A
word is matched whole, so a spelled word with digits or punctuation ranks
like any other, and a word outside the set fails naming the set.

  @enum_rank versions__TIER beta  ->  2

Usage: @enum_rank <PREFIX> <word>

## Private functions

- `__structs__enum_declare_type`
- `__structs__enum_is`
- `__structs__enum_declared`
- `__structs__enum_words`
- `__structs__enum_bind`
- `__structs__enum_member`
- `__structs__enum_require_name`
- `__structs__enum_require_word`
- `__structs__enum_holds`
- `__structs__enum_lower`
- `__structs__enum_lower_char`
- `__structs__enum_is_identifier`

