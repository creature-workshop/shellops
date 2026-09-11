#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
The import providers, one per language, and how a provider gets in.

A provider knows how the files of one language load one another: the words
that do the loading, and the variables a path may be written under. It is a
plugin: a file named <id>.imports.op.sh that defines one function,
@imports.<id>(), with these inner functions (roles) inside it:

  @loaders    The command words that load another file, as a struct array:
              . and source for shell, and import besides for shellops.
  @language   (optional) The language whose files it reads, as
              language_of_path names it (shell). A plugin that names none is
              a vocabulary: its roles exist for another provider to compose
              over, and it reads no files itself.
  @roots      (optional) The variables a path may be written under, as a
              struct object of name -> directory: {"SHELLOPS_DIR": "/repo"}
              lets "$SHELLOPS_DIR/lib/git/api.sh" resolve. Absent means none.

Loading a provider (imports_load_provider) turns the roles into plain
functions named <id>_<role> (shell_loaders), checks the required role
exists, and registers the provider under its language when it names one. A
language has one provider: a second one for the same language fails loudly.
A dialect composes over a vocabulary by calling its roles -- shellops's
@loaders adds import to shell's -- so the dialect is the one provider for
their language and the vocabulary claims nothing.
DOC

__imports_registry__BY_LANGUAGE="${__imports_registry__BY_LANGUAGE:-$(@obj)}"

: <<'DOC'
Prints the name of the plain function that is <role> for the provider <id>.

    imports_provider_fn shell loaders  ->  shell_loaders

Usage: imports_provider_fn <id> <role>
DOC
imports_provider_fn() {
  printf '%s_%s\n' "$1" "$2"
}

: <<'DOC'
Loads the provider <id>, whose plugin file has been imported, and registers
it under its language when it names one. Does nothing when the provider is
already registered, so importing a plugin twice is harmless. Fails, saying
what is wrong, when the required role is missing or the language already has
another provider.

Usage: imports_load_provider <id>
DOC
imports_load_provider() {
  if @is_true "$(imports_provider_registered "$1")"; then
    return 0
  fi

  command -v interpreter_load_imports >/dev/null 2>&1 \
    || import "$SHELLOPS_DIR/interpreter/api.sh"
  command -v "$(imports_provider_fn "$1" loaders)" >/dev/null 2>&1 \
    || interpreter_load_imports "$1" "@imports.$1" \
    || return 1

  imports_register_provider "$1"
}

: <<'DOC'
Registers the provider <id> under the language it names. A provider that
names none is left as the vocabulary it is, and one that names a language
another provider already has fails, naming both.

Usage: imports_register_provider <id>
DOC
imports_register_provider() {
  __imports_register_provider__language="$(imports_provider_language "$1")" || return 1
  @defined "$__imports_register_provider__language" || return 0

  __imports_register_provider__holder="$(imports_provider_for "$__imports_register_provider__language")"
  if @defined "$__imports_register_provider__holder" \
    && [ "$__imports_register_provider__holder" != "$1" ]; then
    __imports_registry__clash \
      "$__imports_register_provider__language" \
      "$__imports_register_provider__holder" \
      "$1"
    return 1
  fi

  __imports_registry__BY_LANGUAGE="$(@set \
    "$__imports_registry__BY_LANGUAGE" \
    "$__imports_register_provider__language" \
    "$1"
  )"
}

: <<'DOC'
Fails, naming the two providers that both claim <language>.

args:
  $1  The language
  $2  The provider registered for it
  $3  The provider being registered
DOC
__imports_registry__clash() {
  error "imports_register_provider: providers '$2' and '$3' both read $1 files"
  return 1
}

: <<'DOC'
Prints true when the provider <id> is the one registered for its language,
false otherwise -- including for a vocabulary, which names no language, and
for an id whose plugin was never loaded.
DOC
imports_provider_registered() {
  __imports_provider_registered__language="$(imports_provider_language "$1")"
  if ! @defined "$__imports_provider_registered__language"; then
    @false
    return 0
  fi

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
imports_provider_loaders() {
  "$(imports_provider_fn "$1" loaders)"
}

: <<'DOC'
Prints the language the provider <id> reads, or nothing for a vocabulary and
for an id whose plugin was never loaded.
DOC
imports_provider_language() {
  __imports_provider_language__fn="$(imports_provider_fn "$1" language)"
  if command -v "$__imports_provider_language__fn" >/dev/null 2>&1; then
    "$__imports_provider_language__fn"
  fi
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
