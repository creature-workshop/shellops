# lib/testing/imports/shell/scan.sh (module)

Reading the files a shell file loads, as the shell reads them: the reader the
shell-family providers answer @edges through.

One awk pass over every file of a language answers for all of them: the
shared shell lexer (lib/git/shell_lex.awk) splits each command into words, so
a loading word inside quotes or a heredoc body never counts; continuations.awk
first joins a backslash-continued command into the one line the shell runs;
prefilter.awk spares the lexer every line that can neither open a heredoc nor
load a file; and targets.awk prints the arguments of every command whose word
loads a file. edges.jq then resolves each target to the project-relative
file it names.

## Public functions

### `testing__imports__shell__edges`

Prints the loads among <files> (one per line, $PROJ-relative) as a struct
array of {from, to} edges, project-relative and unique, for a shell-family
provider whose loading words are <loaders> (a struct array) and whose roots
are <roots> (a struct object of variable name -> directory). A target no
static read can name is left out.

  testing__imports__shell__edges '[".", "import"]' '{"SHELLOPS_DIR": "/repo"}' 'lib/git/api.sh'
  ->  [{"from": "lib/git/api.sh", "to": "lib/structs/api.sh"}, ...]

Usage: testing__imports__shell__edges <loaders> <roots> <files>

### `testing__imports__shell__scan_targets`

Prints the loads the files under <root> make, one per line as
"<file>TAB<target>": the file relative to <root>, and the target as written,
quotes bound away but variables unexpanded. <loaders> is the struct array
of loading words and <files> the files to read, one per line, relative to
<root>.

  testing__imports__shell__scan_targets "$PROJ" '[".", "import"]' 'lib/git/api.sh'
  ->  lib/git/api.sh<TAB>$SHELLOPS_DIR/lib/structs/api.sh
      lib/git/api.sh<TAB>$SHELLOPS_DIR/lib/string/api.sh

Usage: testing__imports__shell__scan_targets <root> <loaders> <files>

## Private functions

- `__testing__imports__shell__scan__awk`

