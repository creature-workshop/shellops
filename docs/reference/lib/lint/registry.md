# lib/lint/registry.sh (fragment)

The list of lint checks, and how a check gets onto it.

A check is a plugin: a file named <name>.check.op.sh that defines one function,
@check.<name>(), with five inner functions (roles) inside it:

  @run <opts> <files...>  Lints the files. Prints one line per finding, as
                          "<file>:<line>: <message>", and nothing else.
                          Returns 0 when every file is clean, 1 when not.
                          <opts> is a struct with .added_only (only new lines
                          count) and .config (the repository's lint.json).
  @languages              The file types the check reads: a struct array of
                          shell, awk, jq, markdown.
  @scopes                 Where the check reads them: a struct array of code,
                          tests. A file is tests when it sits under one of
                          lint.json's test trees.
  @summary                The rule, in one line. This is what --list prints
                          and the headline of a failing check's verdict.
  @hint                   How to satisfy the rule, one or more lines. The
                          engine prints it after a failing check's findings,
                          and --explain prints it with the summary.

Loading a check (lint_load_check) turns the inner roles into plain functions
named <prefix>_<role>, where <prefix> is the check name with dashes turned to
underscores (doc-comment -> doc_comment_run), checks that all five exist and
that @languages and @scopes only use the words above, and adds the name to the
list. The list is the order checks run in and the order --list prints.

## Public functions

### `lint_registry_knows_language`

Prints true when <language> is one a check may read (shell, awk, jq or
markdown), false otherwise. The classifier names more languages than the
linter reads, so the listing asks here before it lists a file.

### `lint_check_prefix`

Prints the function prefix a check's roles live under: its name with dashes
turned to underscores.

    lint_check_prefix doc-comment  ->  doc_comment

### `lint_check_fn`

Prints the name of the plain function that is <role> for the check <name>.

    lint_check_fn doc-comment run  ->  doc_comment_run

Usage: lint_check_fn <name> <role>

### `lint_load_check`

Loads and registers the check <name>, whose plugin file has been imported.
Does nothing when the check is already registered, so importing a plugin
twice is harmless. Fails, saying what is wrong, when the plugin is missing a
role or uses a language or scope word the registry does not know.

Usage: lint_load_check <name>

### `lint_register_check`

Adds the check <name> to the list, after checking its plain role functions
exist and its @languages and @scopes use only known words. Fails, naming
every problem, when they do not.

Usage: lint_register_check <name>

### `lint_check_registered`

Prints true when a check named <name> is on the list, false otherwise.

### `lint_registry_names`

Prints the names of every check on the list, as a struct array, in the order
they run.

### `lint_unknown_checks`

Prints the <names> that are not on the list, as a struct array. Empty when
every name is a check.

    lint_unknown_checks '["indent","bogus"]'  ->  ["bogus"]

### `lint_check_languages`

Prints the check <name>'s @languages: a struct array.

### `lint_check_scopes`

Prints the check <name>'s @scopes: a struct array.

### `lint_check_summary`

Prints the check <name>'s @summary: its rule, in one line.

### `lint_check_hint`

Prints the check <name>'s @hint: how to satisfy its rule, one or more lines.

### `lint_check_verdict`

Prints the check <name>'s verdict: its summary as the error headline, then
each line of its hint. This follows a failing check's findings.

### `lint_explain_check`

Prints what --explain <name> shows: the check's rule and how to satisfy it.

### `lint_check_run`

Runs the check <name>'s @run over <files> with <opts>, returning what it
returns.

Usage: lint_check_run <name> <opts> <files...>

### `lint_describe_checks`

Prints one line per check on the list: its name, languages, scopes and rule.
This is what --list prints.

## Private functions

- `__lint__registry__missing_roles`
- `__lint__registry__unknown_words`
- `__lint__registry__unknown_in`
- `__lint__registry__is_named`
- `__lint__registry__collect_unknown`
- `__lint__registry__hint_lines`
- `__lint__registry__describe`

