# lib/testing/imports/registry.sh (fragment)

The import providers, one per language, and how a provider gets in.

A provider knows how the files of one language load one another. It is a
plugin: a file named <id>.imports.op.sh that defines one function,
@imports.<id>(), with these inner functions (roles) inside it:

  @language   The language whose files it reads, as language__of_path names
              it (shell, cargo). A plugin that names none is a vocabulary:
              its roles exist for another provider to compose over, and it
              reads no files itself.
  @edges      The loads among the files it is handed (one per line,
              $PROJ-relative), as a struct array of {from, to} edges,
              project-relative. Required of a provider that names a language.
  @loaders    The shell family's command words that load another file, as a
  @roots      struct array, and the variables a path may be written under,
              as a struct object of name -> directory. The shell scanner
              (shell/scan.sh) reads both when a shell-family provider answers
              @edges through it; a provider for another language needs
              neither.

Loading a provider (testing__imports__load_provider) turns the roles into plain
functions named <id>_<role> (shellops_edges) and registers the provider
under its language when it names one. A language has one provider: a second
one for the same language fails loudly, and so does a provider that names a
language without answering @edges. A dialect composes over a vocabulary by
calling its roles -- shellops's @loaders adds import to shell's -- so the
dialect is the one provider for their language and the vocabulary claims
nothing.

## Public functions

### `testing__imports__provider_fn`

Prints the name of the plain function that is <role> for the provider <id>.

    testing__imports__provider_fn shell loaders  ->  shell_loaders

Usage: testing__imports__provider_fn <id> <role>

### `testing__imports__load_provider`

Loads the provider <id>, whose plugin file has been imported, and registers
it under its language when it names one. Does nothing when the provider is
already registered, so importing a plugin twice is harmless. Fails, saying
what is wrong, when the required role is missing or the language already has
another provider.

Usage: testing__imports__load_provider <id>

### `testing__imports__register_provider`

Registers the provider <id> under the language it names. A provider that
names none is left as the vocabulary it is; one that names a language without
answering @edges fails, and so does one naming a language another provider
already has, naming both.

Usage: testing__imports__register_provider <id>

### `testing__imports__provider_registered`

Prints true when the provider <id> is the one registered for its language,
false otherwise -- including for a vocabulary, which names no language, and
for an id whose plugin was never loaded.

### `testing__imports__provider_for`

Prints the id of the provider registered for <language>, or nothing.

### `testing__imports__provider_languages`

Prints the languages that have a provider, as a struct array.

### `testing__imports__provider_edges`

Prints the loads among <files> (one per line, $PROJ-relative) as the provider
<id> reads them: a struct array of {from, to} edges, project-relative.

Usage: testing__imports__provider_edges <id> <files>

### `testing__imports__provider_language`

Prints the language the provider <id> reads, or nothing for a vocabulary and
for an id whose plugin was never loaded.

## Private functions

- `__testing__imports__registry__loaded`
- `__testing__imports__registry__clash`

