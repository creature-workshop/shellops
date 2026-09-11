#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
The import providers, one per language, and how a provider gets in.

A provider knows how the files of one language load one another: the words
that do the loading, and the variables a path may be written under. It is a
plugin: a file named <id>.imports.op.sh that defines one function,
@imports.<id>(), with these inner functions (roles) inside it:

  @language   The language whose files it reads, as language_of_path names
              it (shell).
  @words      The command words that load another file, as a struct array:
              . and source for shell, and import besides for shellops.
  @roots      (optional) The variables a path may be written under, as a
              struct object of name -> directory: {"SHELLOPS_DIR": "/repo"}
              lets "$SHELLOPS_DIR/lib/git/api.sh" resolve. Absent means none.
  @extends    (optional) The id of the provider this one composes over. A
              dialect adds its words and roots to the base's by calling the
              base's roles, and registering the dialect replaces the base for
              their language.

Loading a provider (imports_load_provider) turns the roles into plain
functions named <id>_<role> (shell_words), loads the provider it extends
first, checks the required roles exist, and registers it under its language.
A language has one provider: a dialect replaces the provider it extends, and
a second provider for a language that names no such relation fails loudly.
DOC

__imports_registry__BY_LANGUAGE="${__imports_registry__BY_LANGUAGE:-$(@obj)}"

: <<'DOC'
Prints the name of the plain function that is <role> for the provider <id>.

    imports_provider_fn shell words  ->  shell_words

Usage: imports_provider_fn <id> <role>
DOC
imports_provider_fn() {
  printf '%s_%s\n' "$1" "$2"
}

: <<'DOC'
Loads and registers the provider <id>, whose plugin file has been imported,
after loading the provider it extends. Does nothing when the provider is
already registered, so importing a plugin twice is harmless. Fails, saying
what is wrong, when a required role is missing or the language already has an
unrelated provider.

Usage: imports_load_provider <id>
DOC
imports_load_provider() {
  if @is_true "$(imports_provider_registered "$1")"; then
    return 0
  fi

  command -v interpreter_load_imports >/dev/null 2>&1 \
    || import "$SHELLOPS_DIR/interpreter/api.sh"
  command -v "$(imports_provider_fn "$1" words)" >/dev/null 2>&1 \
    || interpreter_load_imports "$1" "@imports.$1" \
    || return 1

  __imports_registry__load_base "$1" || return 1
  imports_register_provider "$1"
}

: <<'DOC'
Loads the provider <id> extends, when it names one, so the base's roles exist
before the dialect's are called.
DOC
__imports_registry__load_base() {
  __imports_registry__load_base__base="$(imports_provider_extends "$1")"
  @defined "$__imports_registry__load_base__base" || return 0
  imports_load_provider "$__imports_registry__load_base__base"
}

: <<'DOC'
Registers the provider <id> under its language. A dialect takes the place of
the provider it extends, a base whose dialect is already registered is left
out, and any other clash of two providers over one language fails, naming
both.

Usage: imports_register_provider <id>
DOC
imports_register_provider() {
  __imports_register_provider__language="$("$(imports_provider_fn "$1" language)")" || return 1
  __imports_register_provider__holder="$(imports_provider_for "$__imports_register_provider__language")"

  case "$(__imports_registry__claim "$1" "$__imports_register_provider__holder")" in
    take) __imports_registry__set "$__imports_register_provider__language" "$1" ;;
    keep) ;;
    *) __imports_registry__clash "$__imports_register_provider__language" "$__imports_register_provider__holder" "$1" ;;
  esac
}

: <<'DOC'
Prints what registering <id> does to the language <holder> currently has:
take (no holder, the same provider, or <id> extends it), keep (<holder>
extends <id>, so the dialect stays), or clash.

Usage: __imports_registry__claim <id> <holder>
DOC
__imports_registry__claim() {
  if ! @defined "$2" || [ "$2" = "$1" ]; then
    printf 'take\n'
  elif [ "$(imports_provider_extends "$1")" = "$2" ]; then
    printf 'take\n'
  elif [ "$(imports_provider_extends "$2")" = "$1" ]; then
    printf 'keep\n'
  else
    printf 'clash\n'
  fi
}

: <<'DOC'
Records <id> as the provider for <language>.
DOC
__imports_registry__set() {
  __imports_registry__BY_LANGUAGE="$(@set "$__imports_registry__BY_LANGUAGE" "$1" "$2")"
}

: <<'DOC'
Fails, naming the two providers that both claim <language> without one
extending the other.

args:
  $1  The language
  $2  The provider registered for it
  $3  The provider being registered
DOC
__imports_registry__clash() {
  error "imports_register_provider: providers '$2' and '$3' both read $1 files, and neither extends the other"
  return 1
}

: <<'DOC'
Prints true when the provider <id> is the one registered for its language,
false otherwise -- including for a base its dialect has replaced, and for an
id whose plugin was never loaded.
DOC
imports_provider_registered() {
  if ! command -v "$(imports_provider_fn "$1" language)" >/dev/null 2>&1; then
    @false
    return 0
  fi

  __imports_provider_registered__language="$("$(imports_provider_fn "$1" language)")"
  if [ "$(imports_provider_for "$__imports_provider_registered__language")" = "$1" ]; then
    @true
  else
    @false
  fi
}

: <<'DOC'
Prints the id of the provider registered for <language>, or nothing.
DOC
imports_provider_for() {
  @get "$__imports_registry__BY_LANGUAGE" "$1" ''
}

: <<'DOC'
Prints the languages that have a provider, as a struct array.
DOC
imports_provider_languages() {
  @keys "$__imports_registry__BY_LANGUAGE"
}

: <<'DOC'
Prints the loading words of the provider <id>, as a struct array.
DOC
imports_provider_words() {
  "$(imports_provider_fn "$1" words)"
}

: <<'DOC'
Prints the roots of the provider <id> as a struct object of variable name ->
directory, empty for a provider that declares none.
DOC
imports_provider_roots() {
  __imports_provider_roots__fn="$(imports_provider_fn "$1" roots)"
  if command -v "$__imports_provider_roots__fn" >/dev/null 2>&1; then
    "$__imports_provider_roots__fn"
  else
    @obj
  fi
}

: <<'DOC'
Prints the id of the provider <id> extends, or nothing for one that stands
alone.
DOC
imports_provider_extends() {
  __imports_provider_extends__fn="$(imports_provider_fn "$1" extends)"
  if command -v "$__imports_provider_extends__fn" >/dev/null 2>&1; then
    "$__imports_provider_extends__fn"
  fi
}
